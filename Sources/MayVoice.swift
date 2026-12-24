import Foundation
import CoreAudio
import AudioToolbox
import SoundAnalysis
import AVFoundation

// Stream only state transitions and timestamps. Do not retain audio history.
struct Gate {
    var first = 0.0, peak = 0.0
    var hits = 0
    mutating func add(_ score:Double,_ center:Double)->Double? {
        guard score>=0.16 else {hits=0;peak=0;return nil}
        if hits==0 {first=center}
        hits+=1
        peak=max(peak,score)
        if (hits>=2 && peak>=0.48) || (hits>=3 && peak>=0.26) {
            return max(0,first-0.12)
        }
        return nil
    }
}
struct Sections {
    var gate=Gate()
    var lastVocal:Double?
    var hadVoice=false
    var evidence=0
    var sentQuiet=false
    mutating func add(_ score:Double,_ time:Double)->(String,Double)? {
        if let last=lastVocal {
            if score>=0.075 {
                lastVocal=time
                if score>=0.16 {evidence+=1}
            } else if time-last>=5 {
                lastVocal=nil
                gate=Gate()
                if evidence>=4 {return ("gap",last+0.32)}
                hadVoice=false
            }
            return nil
        }
        guard let start=gate.add(score,time) else{
            if !hadVoice && !sentQuiet && time>=3.5 && gate.hits==0 {
                sentQuiet=true
                return ("quiet",time)
            }
            return nil
        }
        let event=hadVoice ? "return" : "start"
        hadVoice=true
        lastVocal=time
        evidence=gate.hits
        return (event,start)
    }
}
final class Listener:NSObject,SNResultsObserving {
    var sections=Sections()
    var vocalDetected:()->Void = {}
    var zero:Double=0

    var finish:(String)->Void = {_ in}
    func request(_ request:SNRequest,didProduce result:SNResult) {
        guard let c=result as? SNClassificationResult else{return}
        let score=c.classifications.reduce(0.0){v,e in
            switch e.identifier {case "singing","choir_singing","rapping":return v+e.confidence;default:return v}
        }
        let speech=c.classifications.first(where:{$0.identifier=="speech"})?.confidence ?? 0
        let vocal=speech>0.54 && speech>score*2.5 ? 0 : score
        let t=c.timeRange.start.seconds+c.timeRange.duration.seconds/2
        DispatchQueue.main.async {
            if vocal>=0.13 {self.vocalDetected()}
            if let (state,timestamp)=self.sections.add(vocal,t) {
                print(state,self.zero+timestamp)
                fflush(stdout)
            }

        }
    }
    func request(_ request:SNRequest,didFailWithError error:Error){
        DispatchQueue.main.async{self.finish("model")}
    }
}
func targets(_ prefix:String)->[AudioObjectID] {
    let system=AudioObjectID(kAudioObjectSystemObject)
    var p=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyProcessObjectList,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
    var n:UInt32=0
    guard AudioObjectGetPropertyDataSize(system,&p,0,nil,&n)==0,n>0 else{return []}
    var ids=[UInt32](repeating:0,count:Int(n)/4)
    guard AudioObjectGetPropertyData(system,&p,0,nil,&n,&ids)==0 else{return []}
    return ids.filter{id in
        var running:UInt32=0
        n=4;p.mSelector=kAudioProcessPropertyIsRunningOutput
        guard AudioObjectGetPropertyData(id,&p,0,nil,&n,&running)==0,running != 0 else{return false}
        var str:Unmanaged<CFString>?
        n=UInt32(MemoryLayout<CFString>.size);p.mSelector=kAudioProcessPropertyBundleID
        guard AudioObjectGetPropertyData(id,&p,0,nil,&n,&str)==0,let name=str?.takeRetainedValue() as String? else{return false}
        return name==prefix || name.hasPrefix(prefix+".")
    }
}
final class Signal {var seen=false}
final class Meter {
    var tap:AudioObjectID=0, device:AudioObjectID=0
    var proc:AudioDeviceIOProcID?
    var smart:SmartAudio?
    let listener=Listener()
    var analyzer:SNAudioStreamAnalyzer?
    var audible=false
    let worker=DispatchQueue(label:"may.vocal",qos:.utility,autoreleaseFrequency:.workItem)
    func end(_ value:String) -> Never {
        if let proc {
            AudioDeviceStop(device,proc)
            AudioDeviceDestroyIOProcID(device,proc)
        }
        if device != 0 {AudioHardwareDestroyAggregateDevice(device)}
        if tap != 0 {AudioHardwareDestroyProcessTap(tap)}
        print(value);fflush(stdout)
        exit(0)
    }
    private var nextFrame:Int64=0
    private var sum:Float=0
    private var points=0
    func sendLevel(_ b:AVAudioPCMBuffer,_ pos:Int64){
        let x=b.floatChannelData![0]
        for i in stride(from:0,to:Int(b.frameLength),by:8){sum+=x[i]*x[i];points+=1}
        guard pos>=nextFrame,points>0 else{return}
        let rms=sqrt(sum/Float(points))
        print("level",min(1,sqrt(rms*4)));fflush(stdout)
        sum=0;points=0;nextFrame=pos+Int64(b.format.sampleRate/12)
    }
    func start(_ player:String) throws {
        let ids=targets(player)
        guard !ids.isEmpty else{end("offline")}
        let desc=CATapDescription(monoMixdownOfProcesses:ids)
        desc.isPrivate=true
        desc.muteBehavior = .unmuted
        desc.name="Mây · Căn giọng hát"
        guard AudioHardwareCreateProcessTap(desc,&tap)==0 else{end("access")}
        var address=AudioObjectPropertyAddress(mSelector:kAudioTapPropertyFormat,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        var asbd=AudioStreamBasicDescription(),n=UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(tap,&address,0,nil,&n,&asbd)==0,let fmt=AVAudioFormat(streamDescription:&asbd),fmt.channelCount==1,fmt.commonFormat == .pcmFormatFloat32 else{end("format")}
        let config:[String:Any]=[
          kAudioAggregateDeviceNameKey:"Mây · Căn giọng hát",
          kAudioAggregateDeviceUIDKey:UUID().uuidString,
          kAudioAggregateDeviceIsPrivateKey:true,
          kAudioAggregateDeviceTapAutoStartKey:true,
          kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:desc.uuid.uuidString,kAudioSubTapDriftCompensationKey:true]]]
        guard AudioHardwareCreateAggregateDevice(config as CFDictionary,&device)==0 else{end("device")}
        if args.last != "levels" {
        let analyzer=SNAudioStreamAnalyzer(format:fmt)
        self.analyzer=analyzer
        let r=try SNClassifySoundRequest(classifierIdentifier:.version1)
        r.windowDuration=CMTime(seconds:1,preferredTimescale:16000)
        r.overlapFactor=0.5
        listener.finish={ [weak self] value in self?.end(value) }
        try analyzer.add(r,withObserver:listener)
        }
        let buffers=(0..<4).map{_ in AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:8192)!}
        let slots=DispatchSemaphore(value:buffers.count)
        let stream=DispatchQueue(label:"may.pcm",qos:.userInitiated)
        let feed:((AVAudioPCMBuffer,Int64,Double)->Void)?
        if #available(macOS 26,*),args.count==3,["vi_VN","en_US"].contains(args[2]),
           let window=ListeningWindow(fmt,args[2],worker) {
            let extra=SmartAudio(fmt,args[2],worker)
            smart=extra
            let q=worker
            listener.vocalDetected={
                window.vocal()
                q.async{extra?.vocalAt=ProcessInfo.processInfo.systemUptime}
            }
            feed={window.push($0,$1,$2);extra?.push($0,$1,$2)}
        }else{feed=nil}
        var index=0,frame:Int64=0
        let signal=Signal()
        let rate=fmt.sampleRate
        let status=AudioDeviceCreateIOProcIDWithBlock(&proc,device,stream){[self] _,input,_,_,_ in
            let b=input.pointee.mBuffers
            let count=Int(b.mDataByteSize)/4
            guard count>0,count<=8192,let src=b.mData else{return}
            let pos=frame
            frame+=Int64(count)
            guard slots.wait(timeout:.now()) == .success else{return}
            let buf=buffers[index]
            index=(index+1)%buffers.count
            buf.frameLength=AVAudioFrameCount(count)
            memcpy(buf.floatChannelData![0],src,count*4)
            if pos==0 {
                let zero=ProcessInfo.processInfo.systemUptime-Double(count)/rate
                DispatchQueue.main.async{self.listener.zero=zero}
            }
            let origin=ProcessInfo.processInfo.systemUptime-Double(pos+Int64(count))/rate
            worker.async {
                defer{slots.signal()}
                if !signal.seen {
                    let samples=buf.floatChannelData![0]
                    if stride(from:0,to:count,by:8).contains(where:{abs(samples[$0])>0.0001}){
                        signal.seen=true
                        DispatchQueue.main.async{self.audible=true}
                    }
                }
                self.analyzer?.analyze(buf,atAudioFramePosition:pos)
                self.sendLevel(buf,pos)
                feed?(buf,pos,origin)
            }
        }
        guard status==0,let proc,AudioDeviceStart(device,proc)==0 else{end("access")}
        DispatchQueue.main.asyncAfter(deadline:.now()+10){if !self.audible{self.end("silent")}}
        DispatchQueue.main.asyncAfter(deadline:.now()+6){_ = malloc_zone_pressure_relief(nil,0)}
        DispatchQueue.main.asyncAfter(deadline:.now()+2400){self.end("timeout")}
    }
}
let args=CommandLine.arguments
guard args.count==2 || args.count==3 else {exit(1)}
if args[1]=="test" {
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:1)!
    let block=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:1024)!
    block.frameLength=1024
    let measure=Meter()
    for (i,gain) in [Float(0),0.0625,0.25].enumerated(){
        block.floatChannelData![0].update(repeating:gain,count:1024)
        measure.sendLevel(block,Int64(i*4800))
    }
    var gate=Gate()
    precondition(gate.add(0.7,2)==nil && gate.add(0.02,2.35)==nil)
    precondition(gate.add(0.22,46)==nil && gate.add(0.35,46.35)==nil && gate.add(0.37,46.7) != nil)
    let r=try SNClassifySoundRequest(classifierIdentifier:.version1)
    precondition(r.knownClassifications.contains("singing"))
    var detector=Sections()
    var events=[String]()
    for i in 0..<260 {
        let t=Double(i)*0.5
        let singing=(10..<25).contains(t) || (28..<49).contains(t) || (68..<81).contains(t) || (99..<122).contains(t)
        if let (event,at)=detector.add(singing || i==115 ? 0.69 : 0.002,t){
            events.append(event)
            print(event,at)
        }
    }
    precondition(events==["quiet","start","gap","return","gap","return","gap"])
    print("gate OK");exit(0)
}
guard ["com.google.Chrome","com.spotify.client"].contains(args[1]) else{exit(1)}
let meter=Meter()
let input=DispatchSource.makeReadSource(fileDescriptor:STDIN_FILENO,queue:.main)
signal(SIGPIPE,SIG_IGN)
input.setEventHandler{
    var cmd:UInt8=0
    guard read(STDIN_FILENO,&cmd,1)==1,cmd==1 else{meter.end("stop")}
    meter.worker.async{meter.smart?.requested=true}
}
input.resume()
do{try meter.start(args[1])}catch{meter.end("model")}
dispatchMain()
