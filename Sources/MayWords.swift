import Foundation

// Keep a short normalized suffix, never a transcript. The reference comes
// from the existing lyrics. Offsets are UTF-16 positions for CATextLayer.
struct LyricEar {
    struct Token {
        let value:String, line:Int, start:Int, fraction:Double
    }
    struct Heard {let word:String, time:Double}
    struct Hit {let line:Int, time:Double, delta:Double, count:Int}
    var tokens=[Token]()
    var positions=[String:[Int]]()
    var recent=[Heard]()
    var pending:Hit?
    var last:Hit?
    var shift=0.0
    var stamps=[Int:[WordStamp]]()
    var lastStamp = -1.0
    mutating func resetWindow(){
        recent.removeAll(keepingCapacity:true);pending=nil;lastStamp = -1
    }
    mutating func resetSegment(){
        resetWindow();last=nil;shift=0
    }
    mutating func releaseIndex(){
        tokens.removeAll();positions.removeAll();resetWindow()
    }
    mutating func prepare(_ lines:[(Double,String)]){
        releaseIndex()
        for (i,row) in lines.prefix(700).enumerated(){
            let value=row.1
            let parts=value.split{!$0.isLetter && !$0.isNumber}
            guard !parts.isEmpty,parts.count<80 else{continue}
            for (j,part) in parts.enumerated(){
                guard tokens.count<6000 else{return}
                let key=MatchKey.norm(String(part))
                if key.isEmpty {continue}
                positions[key,default:[]].append(tokens.count)
                tokens.append(Token(value:key,line:i,start:part.startIndex.utf16Offset(in:value),fraction:Double(j)/Double(parts.count)))
            }
        }
    }
    // Allow one missing or misheard word, but never move the playhead on
    // an isolated word or choose arbitrarily between two identical choruses.
    mutating func hear(_ word:String,at time:Double,lines:[(Double,String)],learned:Double,
                       duration:Double,rough:Bool)->Hit?{
        guard time.isFinite,time>=0,time<duration,time>lastStamp+0.01 else{return nil}
        if time-lastStamp>2.8 {recent.removeAll(keepingCapacity:true)}
        lastStamp=time
        recent.append(Heard(word:word,time:time))
        if recent.count>12 {recent.removeFirst()}
        guard recent.count>=3,let ends=positions[word],ends.count<=180 else{return nil}
        var options=[(pairs:[(Int,Int)],distance:Double)]()
        for end in ends {
            var i=end,j=recent.count-1,skipped=false,pairs=[(Int,Int)]()
            while i>=0 && j>=0 && time-recent[j].time<7 {
                if tokens[i].value==recent[j].word {
                    pairs.append((i,j));i-=1;j-=1
                } else if !skipped && i>0 && j>0 {
                    skipped=true
                    if tokens[i-1].value==recent[j].word {i-=1}
                    else if tokens[i].value==recent[j-1].word {j-=1}
                    else {i-=1;j-=1}
                } else {break}
            }
            guard pairs.count >= 3,Set(pairs.map{tokens[$0.0].value}).count>=3,
                  let first=pairs.last,time-recent[first.1].time>0.22 else{continue}
            let token=tokens[end]
            guard lines.indices.contains(token.line),tokens[first.0].line>=token.line-2 else{continue}
            let distance=abs(time-lines[token.line].0-learned-shift)
            options.append((pairs,distance))
        }
        options.sort{$0.pairs.count==$1.pairs.count ? $0.distance<$1.distance : $0.pairs.count>$1.pairs.count}
        guard let winner=options.first else{return nil}
        let pairs=winner.pairs
        if options.count>1,options[1].pairs.count>=pairs.count-1,
           winner.distance>9 || options[1].distance-winner.distance<6 {return nil}
        let index=tokens[pairs[0].0].line
        let start=lines[index].0+learned
        let end=index+1<lines.count ? lines[index+1].0+learned:duration
        let span=min(6.5,max(0.6,end-start))
        let offsets=pairs.compactMap{p->Double? in
            let token=tokens[p.0]
            guard token.line==index else{return nil}
            return recent[p.1].time-start-span*token.fraction
        }.sorted()
        guard offsets.count>=2,let low=offsets.first,let high=offsets.last,high-low<2.2 else{return nil}
        let delta=offsets[offsets.count/2]
        let hit=Hit(line:index,time:time,delta:delta,count:pairs.count)
        let change=abs(delta-shift)
        let confirmed=pending.map{abs($0.delta-delta)<1.3 && time-$0.time>0.35 && time-$0.time<14 && (delta-shift < -8 ? index > $0.line : index >= $0.line)} ?? false
        let exact = pairs[0].0-pairs.last!.0==pairs.count-1 && pairs[0].1-pairs.last!.1==pairs.count-1
        let letters=pairs.reduce(0){$0+tokens[$1.0].value.count}
        if change>3 || (pairs.count<4 && (!exact || letters<10)) || !rough {
            if !confirmed {
                if pending==nil || time-pending!.time>14 || abs(pending!.delta-delta)>1.3 {pending=hit}
                return nil
            }
        }
        guard rough || abs(delta)<4 else{return nil}
        if let last,index<last.line || time-last.time<0.25 {return nil}
        if change>(rough ? 0.30:0.85) {
            shift = last==nil || change>2.5 ? delta : shift+(delta-shift)*0.48
        }
        pending=nil;last=hit
        for (a,b) in pairs.reversed(){
            let token=tokens[a]
            guard token.line==index else{continue}
            let stamp=WordStamp(time:recent[b].time,start:token.start)
            if let prior=stamps[index]?.last,prior.start>=stamp.start || prior.time>=stamp.time {continue}
            stamps[index,default:[]].append(stamp)
        }
        if stamps.count>32,let oldest=stamps.keys.min(){stamps.removeValue(forKey:oldest)}
        return hit
    }
}

extension Island {
    var listenWords:Bool {
        if #available(macOS 26,*) {
            return wordsEnabled && voiceEnabled && !gaming && !economy && !song.captionsOn &&
                !song.mixedAudio && !ignored && lyricsOn && !song.playahMV &&
                anchors.isEmpty && liveMarks.isEmpty && wordTiming.isEmpty &&
                (approximate || origin=="LRCLIB") && !lines.isEmpty
        }
        return false
    }
    var wordLocale:String {
        let excerpt=lines.prefix(18).map{$0.1}.joined()
        if excerpt.isEmpty {return "vi_VN"}
        return excerpt.range(of:"[ăâđêôơưàáảãạèéìíòóùúýĂÂĐÊÔƠƯẠ-ỹ]",options:.regularExpression) != nil ? "vi_VN":"en_US"
    }
    var displayShift:Double { learned+(ear.last == nil ? replayShift() : ear.shift) }
    func wordStamps(_ i:Int)->[WordStamp]?{
        guard lines.indices.contains(i) else{return nil}
        if let timed=wordTiming[lines[i].0] {return timed}
        return ear.stamps[i]?.map{WordStamp(time:$0.time-displayShift,start:$0.start)}
    }
    func acceptWord(_ encoded:Substring,_ stamp:Double){
        guard listenWords, song.playing, !waitingForVoice, !sideSleeping, stamp>=wordFloor,
              encoded.count<=52,let data=Data(base64Encoded:String(encoded)),
              let word=String(data:data,encoding:.utf8),!word.isEmpty else{return}
        let at=song.position+(stamp-song.sampledAt)*song.rate
        guard song.time-at<14,at<=song.time+0.15,knownRest(at:at)==nil else{return}
        if ear.tokens.isEmpty {ear.prepare(lines)}
        guard let hit=ear.hear(word,at:at,lines:lines,learned:learned,duration:song.duration,rough:approximate) else{return}
        recordHit(hit)
        voiceMessage="Khớp "+String(hit.count)+" chữ · "+Song.stamp(at)
        if traceVoice {print("match",hit.line,hit.count,Song.stamp(at),ear.shift);fflush(stdout)}
        wordIndex=nil;verseIndex=nil
        sideLyric()
    }
}

// Local sequence alignment. Discard insertions and allow missing syllables.
// A duplicated chorus with no temporal evidence is deliberately ambiguous.
extension LyricEar {
    func align(_ heard:[Heard],lines:[(Double,String)],learned:Double)->[Heard] {
        guard heard.count>=4,heard.count<=80,!tokens.isEmpty else{return []}
        let width=tokens.count+1
        var prev=[Int](repeating:0,count:width),row=prev
        var path=[UInt8](repeating:0,count:width*(heard.count+1))
        var best=0,x=0,y=0
        var scores=[Int](repeating:0,count:width)
        for i in 1...heard.count {
            for j in 1..<width {
                let same=heard[i-1].word==tokens[j-1].value
                let a=prev[j-1]+(same ? 3 : -3),b=prev[j]-2,c=row[j-1]-2
                let score=max(0,a,b,c)
                row[j]=score
                path[i*width+j]=score==0 ? 0 : score==a ? 1 : score==b ? 2 : 3
                scores[j]=max(scores[j],score)
                if score>best {best=score;x=i;y=j}
            }
            swap(&prev,&row)
        }
        guard best>=12 else{return []}
        let line=tokens[y-1].line
        for j in 1..<width where scores[j]>=best-2 && abs(tokens[j-1].line-line)>1 {
            if abs(lines[line].0+learned+shift-heard[x-1].time)>7 {return []}
        }
        var result=[Heard]()
        while x>0 && y>0 {
            let d=path[x*width+y]
            if d==0 {break}
            if d==1 && heard[x-1].word==tokens[y-1].value {result.append(heard[x-1])}
            if d != 3 {x-=1}
            if d != 2 {y-=1}
        }
        return result.reversed()
    }
}

extension Island {
    func requestSmart(){
        guard listenWords,speechLocale != nil,!waitingForVoice,let control=voiceInput,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,ProcessInfo.processInfo.thermalState.rawValue<2 else{return}
        let now=ProcessInfo.processInfo.systemUptime
        guard now>=nextSmart,now-wordFloor>=10,
              song.time-(ear.last?.time ?? -100)>14,knownRest(at:song.time)==nil else{return}
        nextSmart=now+24
        try? control.fileHandleForWriting.write(contentsOf:Data([1]))
    }
    func acceptSmart(_ batch:[LyricEar.Heard]){
        guard listenWords,!waitingForVoice,song.playing,batch.count>=4,
              song.time-(ear.last?.time ?? -100)>10 else{return}
        let items=batch.compactMap{w -> LyricEar.Heard? in
            let t=song.position+(w.time-song.sampledAt)*song.rate
            guard w.time>=wordFloor,t>=0,t<=song.time+0.2,song.time-t<19*song.rate,knownRest(at:t)==nil else{return nil}
            return .init(word:w.word,time:t)
        }
        if ear.tokens.isEmpty {ear.prepare(lines)}
        let aligned=ear.align(items,lines:lines,learned:learned)
        if traceVoice {print("smart",items.count,aligned.count);fflush(stdout)}
        guard aligned.count>=4 else{return}
        var candidate=ear
        candidate.resetWindow()
        var accepted:LyricEar.Hit?
        for item in aligned {
            if let hit=candidate.hear(item.word,at:item.time,lines:lines,learned:learned,duration:song.duration,rough:approximate) {accepted=hit}
        }
        guard let hit=accepted,hit.count>=4 else{return}
        ear=candidate
        ear.resetWindow()
        recordHit(hit)
        voiceMessage="Đã khớp bằng Whisper"
        if traceVoice {print("smart match",hit.line,hit.count,Song.stamp(hit.time),ear.shift);fflush(stdout)}
        wordIndex=nil;verseIndex=nil;sideLyric()
    }
    func recordHit(_ hit:LyricEar.Hit){
        guard hit.count>=5,autoMapAllowed,let key=timingKey,let db=timingDefaults,
              abs(hit.delta-ear.shift)<0.9,abs(ear.shift)<60 else{return}
        let onset=lines[hit.line].0+learned+ear.shift
        guard onset>=0,onset<song.duration else{return}
        var map=VideoTiming.load(key,from:db) ?? VideoTiming()
        var list=map.points ?? []
        if let same=list.first(where:{$0.line==hit.line}),abs(same.time-onset)<0.35{return}
        list.removeAll{$0.line==hit.line}
        list.append(.init(line:hit.line,time:onset))
        map.points=Array(list.suffix(48))
        VideoTiming.write(map,key:key,to:db)
    }
    func replayShift()->Double {
        guard wordsEnabled,voiceEnabled,lyricsOn,!song.captionsOn,!song.mixedAudio,
              anchors.isEmpty,liveMarks.isEmpty,!savedPoints.isEmpty,
              let point=savedPoints.last(where:{$0.time<=song.time+0.15}),song.time-point.time<12,
              lines.indices.contains(point.line),!voiceRanges.contains(where:{$0.1>point.time && $0.1<=song.time}) else{return 0}
        let delta=point.time-lines[point.line].0-learned
        guard delta >= -8 || savedPoints.contains(where: {other in
            other.line != point.line && lines.indices.contains(other.line) &&
              abs(other.time-lines[other.line].0-learned-delta)<1.3
        }) else{return 0}
        return delta
    }
}
