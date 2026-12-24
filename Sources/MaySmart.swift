// Only the serial audio worker mutates this ring. Copy a snapshot before
// leaving the worker. The child exits and releases its model after one job.
final class SmartAudio {
    let fmt:AVAudioFormat, locale:String, ring:AVAudioPCMBuffer
    var cursor=0, filled=0, end=0.0, expected:Int64=0
    var vocalAt = -100.0, requested=false, busy=false
    let queue:DispatchQueue
    init?(_ f:AVAudioFormat,_ language:String,_ worker:DispatchQueue){
        guard f.sampleRate<=192000,let b=AVAudioPCMBuffer(pcmFormat:f,frameCapacity:AVAudioFrameCount(f.sampleRate*10)) else{return nil}
        fmt=f;ring=b;locale=String(language.prefix(2));queue=worker
    }
    func push(_ block:AVAudioPCMBuffer,_ pos:Int64,_ origin:Double){
        let n=Int(ring.frameCapacity),m=Int(block.frameLength)
        guard m<=n else{return}
        if expected != pos || (end>0 && abs(origin+Double(pos)/fmt.sampleRate-end)>0.20){filled=0;cursor=0}
        expected=pos+Int64(m);end=origin+Double(expected)/fmt.sampleRate
        let a=ring.floatChannelData![0],b=block.floatChannelData![0],k=min(n-cursor,m)
        (a+cursor).update(from:b,count:k)
        if k<m {a.update(from:b+k,count:m-k)}
        cursor=(cursor+m)%n;filled=min(n,filled+m)
        guard requested,!busy,filled==n,end-vocalAt<3.0 else{return}
        requested=false
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled,ProcessInfo.processInfo.thermalState.rawValue<2,
              let copy=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:ring.frameCapacity) else{return}
        copy.frameLength=ring.frameCapacity
        let dest=copy.floatChannelData![0]
        dest.update(from:a+cursor,count:n-cursor)
        if cursor>0 {(dest+n-cursor).update(from:a,count:cursor)}
        busy=true
        let start=end-10
        DispatchQueue.global(qos:.utility).async {
            defer{self.queue.async{self.busy=false}}
            self.recognize(copy,start)
        }
    }
    func recognize(_ buffer:AVAudioPCMBuffer,_ start:Double){
        guard let target=AVAudioFormat(standardFormatWithSampleRate:16000,channels:1),
              let converter=AVAudioConverter(from:fmt,to:target),
              let dst=AVAudioPCMBuffer(pcmFormat:target,frameCapacity:160000) else{return}
        var sent=false
        var err:NSError?
        let result=converter.convert(to:dst,error:&err){_,status in
            if sent {status.pointee = .endOfStream;return nil}
            sent=true;status.pointee = .haveData;return buffer
        }
        guard result != .error,dst.frameLength>150000 else{return}
        let dir=URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent()
        let child=Process(), input=Pipe(), output=Pipe()
        child.executableURL=dir.appendingPathComponent("MayAlign")
        child.arguments=[dir.deletingLastPathComponent().appendingPathComponent("Resources/base.bin").path,locale]
        child.standardInput=input;child.standardOutput=output;child.standardError=FileHandle.nullDevice
        child.qualityOfService = .utility
        do{
            try child.run()
            try input.fileHandleForWriting.write(contentsOf:Data(bytes:dst.floatChannelData![0],count:Int(dst.frameLength)*4))
            try input.fileHandleForWriting.close()
            let data=output.fileHandleForReading.readDataToEndOfFile()
            child.waitUntilExit()
            guard child.terminationStatus==0,let text=String(data:data,encoding:.utf8) else{return}
            var rows=["smart "+String(start)]
            for row in text.split(separator:"\n").prefix(80){
                let fields=row.split(separator:" ",maxSplits:1)
                guard fields.count==2,let cs=Double(fields[0]),cs>=0,cs<1000 else{continue}
                let token=String(fields[1]).folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:locale)).lowercased().replacingOccurrences(of:"đ",with:"d").filter{$0.isLetter || $0.isNumber}
                if !token.isEmpty {rows.append("ai "+String(start+cs/100)+" "+Data(token.utf8).base64EncodedString())}
            }
            rows.append("done 0")
            print(rows.joined(separator:"\n"));fflush(stdout)
        } catch {if child.isRunning{child.terminate()}}
    }
}
