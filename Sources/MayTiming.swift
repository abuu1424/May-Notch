import Foundation

extension Song {
    var youtubeID:String? {
        guard url.hasPrefix("https://i.ytimg.com/vi/"),
              let id=url.split(separator:"/").dropLast().last,
              id.count==11 else{return nil}
        return String(id)
    }
}

// The key binds a map to one cut of the video and one revision of its lyric sheet.
// Store numerical observations only. A title change alone need not invalidate them.
struct VideoTiming:Codable {
    struct Rest:Codable {let start:Double,end:Double,next:Int}
    struct Point:Codable {let line:Int,time:Double}
    var points:[Point]?=nil
    var onset:Double?
    var rests:[Rest]=[]
    var complete=false
    static func key(_ song:Song,_ sheet:Island.Sheet)->String?{
        guard let id=song.youtubeID,song.duration.isFinite,song.duration>0 else{return nil}
        var hash:UInt64=14695981039346656037
        func mix(_ value:String){
            for b in value.utf8 {hash=(hash ^ UInt64(b)) &* 1099511628211}
            hash=(hash ^ 255) &* 1099511628211
        }
        mix(id);mix(String((song.duration*10).rounded()));mix(sheet.source)
        if sheet.timed.isEmpty {sheet.words.forEach(mix)}
        else {for (t,s) in sheet.timed {mix(String(t));mix(s)}}
        return String(hash,radix:16)
    }
    static func load(_ key:String,from db:UserDefaults)->VideoTiming?{
        guard let data=db.data(forKey:"timing61."+key),data.count<8192,
              let map=try? JSONDecoder().decode(Self.self,from:data),map.rests.count<=24 else{return nil}
        return map
    }
    static func write(_ map:VideoTiming?,key:String,to db:UserDefaults){
        var order=(db.stringArray(forKey:"timing61.index") ?? []).filter{$0 != key}
        if let map,let data=try? JSONEncoder().encode(map) {
            db.set(data,forKey:"timing61."+key);order.append(key)
        } else {db.removeObject(forKey:"timing61."+key)}
        while order.count>80 {db.removeObject(forKey:"timing61."+order.removeFirst())}
        db.set(order,forKey:"timing61.index")
    }
}
extension Island {
    var autoMapAllowed:Bool {
        chrome && timingKey != nil && anchors.isEmpty && liveMarks.isEmpty &&
        !song.captionsOn && !song.mixedAudio && voiceEnabled && lyricsOn
    }
    func rememberTiming(complete:Bool=false){
        guard !restoringTiming,autoMapAllowed,let key=timingKey,let db=timingDefaults,
              voiceStart != nil || !voiceRanges.isEmpty else{return}
        let ranges=voiceRanges.sorted{$0.0<$1.0}.prefix(24).map{VideoTiming.Rest(start:$0.0,end:$0.1,next:$0.2)}
        let finished=complete && voiceStart != nil && voiceRanges.count<=24
        VideoTiming.write(VideoTiming(points:VideoTiming.load(key,from:db)?.points,onset:voiceStart,rests:ranges,complete:finished),key:key,to:db)
        timingComplete=finished
    }
    func restoreTiming(){
        guard autoMapAllowed,let key=timingKey,let db=timingDefaults,
              let map=VideoTiming.load(key,from:db) else{return}
        savedPoints=(map.points ?? []).sorted{$0.time<$1.time}
        restoringTiming=true
        defer{restoringTiming=false}
        if let t=map.onset {alignVoice(t)}
        for r in map.rests where r.start>=0 && r.end>r.start && r.end<song.duration && lines.indices.contains(r.next) && r.next>0 {
            gapAt=r.start;gapNext=r.next;resumeLyrics(r.end)
        }
        timingComplete=map.complete && voiceStart != nil && voiceRanges.count==map.rests.count
        if traceVoice {print("video map restored",voiceStart ?? -1,voiceRanges.count,timingComplete);fflush(stdout)}
    }
    func knownRest(at t:Double)->(Double,Double,Int)? {
        return voiceRanges.first{$0.0<=t && t<$0.1}
    }
}
