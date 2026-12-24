import Speech
import AVFoundation

// All PCM stays in memory. Bound the queue even if the dictation service stalls.
@available(macOS 26.0,*)
final class LocalDictation: @unchecked Sendable {
    let analyzer:SpeechAnalyzer
    let converter:AVAudioConverter
    let input:AsyncStream<AnalyzerInput>.Continuation
    var resultTask:Task<Void,Never>?
    var startTask:Task<Void,Never>?
    var base:Double?
    var expected:Int64?
    var closed=false
    let locale:Locale
    init?(_ format:AVAudioFormat, locale:Locale) async {
        guard await DictationTranscriber.installedLocales.contains(where:{$0.identifier==locale.identifier}) else{return nil}
        self.locale=locale
        let dict=DictationTranscriber(locale:locale,contentHints:[],transcriptionOptions:[],reportingOptions:[.volatileResults,.frequentFinalization],attributeOptions:[.audioTimeRange,.transcriptionConfidence])
        guard let dest=await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:[dict]),
              let cv=AVAudioConverter(from:format,to:dest) else{return nil}
        converter=cv
        let (stream,sink)=AsyncStream.makeStream(of:AnalyzerInput.self,bufferingPolicy:.bufferingNewest(32))
        input=sink
        let engine=SpeechAnalyzer(modules:[dict],options:.init(priority:.utility,modelRetention:.whileInUse))
        analyzer=engine
        startTask=Task {
            do{try await engine.start(inputSequence:stream)}
            catch{sink.finish()}
        }
        resultTask=Task { [weak self] in
            var lastEnd = -1.0
            do {
                for try await result in dict.results {
                    guard !Task.isCancelled,let zero=self?.origin() else{return}
                    var batch=[String]()
                    for run in result.text.runs {
                        guard let r=run.audioTimeRange,r.start.seconds.isFinite,r.duration.seconds>0 else{continue}
                        let at=r.start.seconds
                        if !result.isFinal && result.range.end.seconds-at<0.45 {continue}
                        if at<=lastEnd+0.012 {continue}
                        let raw=String(result.text[run.range].characters)
                        let tokens=raw.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:locale).lowercased().replacingOccurrences(of:"đ",with:"d").split{!$0.isLetter && !$0.isNumber}
                        guard !tokens.isEmpty,tokens.count<=6 else{continue}
                        for (i,w) in tokens.enumerated() where w.utf8.count<=36 {
                            let stamp=zero+at+Double(i)*r.duration.seconds/Double(tokens.count)
                            let word=Data(w.utf8).base64EncodedString()
                            batch.append("word "+String(stamp)+" "+word)
                        }
                        lastEnd=at
                    }
                    if !batch.isEmpty && !Task.isCancelled {
                        print(batch.suffix(24).joined(separator:"\n"));fflush(stdout)
                    }
                }
            }catch{}
        }
    }
    private let lock=NSLock()
    func origin()->Double? {lock.lock();defer{lock.unlock()};return base}
    func push(_ pcm:AVAudioPCMBuffer,_ pos:Int64,_ zero:Double){
        guard !closed else{return}
        let rate=pcm.format.sampleRate
        if base==nil {lock.lock();base=zero+Double(pos)/rate;lock.unlock()}
        if let expected,expected != pos {stop();return}
        expected=pos+Int64(pcm.frameLength)
        let target=converter.outputFormat
        let capacity=AVAudioFrameCount(ceil(Double(pcm.frameLength)*target.sampleRate/rate)+64)
        guard let out=AVAudioPCMBuffer(pcmFormat:target,frameCapacity:capacity) else{return}
        var sent=false
        var error:NSError?
        let status=converter.convert(to:out,error:&error){_,flag in
            if sent {flag.pointee = .noDataNow;return nil}
            sent=true;flag.pointee = .haveData;return pcm
        }
        guard status != .error else{stop();return}
        if out.frameLength>0, case .dropped = input.yield(AnalyzerInput(buffer:out)){stop()}
    }
    func stop(){
        if closed{return}
        closed=true;input.finish();resultTask?.cancel();startTask?.cancel()
        let engine=analyzer
        Task {await engine.cancelAndFinishNow()}
    }
}

// All state transitions and PCM consumption run on the existing serial audio worker.
// Keep only an in-memory two second pre-roll for a possible return from an interlude.
@available(macOS 26,*)
final class ListeningWindow: @unchecked Sendable {
    let queue:DispatchQueue, format:AVAudioFormat, locale:Locale
    var live:LocalDictation?
    var opening=false, exhausted=false
    var until:Double=0, began:Double=0, next:Double=0
    let ring:AVAudioPCMBuffer
    var cursor=0, filled=0
    var previous:Int64?
    init?(_ format:AVAudioFormat,_ code:String,_ queue:DispatchQueue){
        self.format=format;locale=Locale(identifier:code);self.queue=queue
        guard let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(format.sampleRate*2)) else{return nil}
        ring=buffer
    }
    func vocal(){
        queue.async{ self.until=ProcessInfo.processInfo.systemUptime+5.5 }
    }
    func push(_ pcm:AVAudioPCMBuffer,_ pos:Int64,_ zero:Double){
        let t=ProcessInfo.processInfo.systemUptime
        guard !exhausted else{return}
        if let live,live.closed || t>until || t-began>52 {
            live.stop();self.live=nil;next=t+(t>until ? 0 : 1)
        }
        if let live {
            if filled>0 {
                let n=Int(ring.frameCapacity)
                let start=(cursor+n-filled)%n
                if previous==pos,let block=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(filled)){
                    block.frameLength=AVAudioFrameCount(filled)
                    let first=min(n-start,filled)
                    let dest=block.floatChannelData![0],src=ring.floatChannelData![0]
                    dest.update(from:src+start,count:first)
                    if first<filled {(dest+first).update(from:src,count:filled-first)}
                    live.push(block,pos-Int64(filled),zero)
                }
                filled=0;cursor=0
            }
            live.push(pcm,pos,zero)
            return
        }
        let n=Int(ring.frameCapacity),count=Int(pcm.frameLength)
        guard count<=n else{return}
        if previous != pos {filled=0;cursor=0}
        previous=pos+Int64(count)
        let first=min(n-cursor,count)
        let dest=ring.floatChannelData![0],src=pcm.floatChannelData![0]
        (dest+cursor).update(from:src,count:first)
        if first<count {dest.update(from:src+first,count:count-first)}
        cursor=(cursor+count)%n;filled=min(n,filled+count)
        guard !opening,t<until,t>=next else{return}
        opening=true
        Task {
            let session=await LocalDictation(format,locale:locale)
            queue.async{
                self.opening=false
                self.exhausted=session==nil
                self.began=ProcessInfo.processInfo.systemUptime
                self.live=session
            }
        }
    }
}
