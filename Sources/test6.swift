func verify6(_ app:App){
    var timing=[Double:[WordStamp]]()
    let lines=parseLRC("[00:07.00]<00:07.00>Mây <00:08.10>ơi\n[00:15.00]Dòng hai",&timing)
    precondition(lines.count==2 && lines[0].1=="Mây ơi" && timing[7]?[1].start==4)
    precondition(WordStamp.decode("Chữ <abc>").0=="Chữ <abc>")
    var loop=Loop()
    loop.mark(10);loop.mark(8);loop.mark(16)
    precondition(loop.a==8 && loop.b==16)
    loop.mark(17);precondition(loop.a==nil)
    let v=app.island
    v.deadline=Date().addingTimeInterval(750);v.studyBar()
    precondition(!v.studyLine.isHidden)
    v.gaming=true;v.studyBar();precondition(v.studyLine.isHidden)
    v.gaming=false;v.deadline=nil
    v.song=Song(title:"Thử",position:8.2,duration:180)
    v.lines=lines;v.wordTiming=timing;v.lyricsOn=true
    v.setOpen(true);v.reading=true;v.refresh()
    precondition(v.wordIndex==1)
    v.setOpen(false)
    print("PASS 2 · LRC, A–B, study, timed word")
    for i in 0..<12 {v.setOpen(true);v.setOpen(false);v.volumeHUD(0.4,light:i%2==0)}
    v.links=[URL(string:"https://example.org")!]
    v.showShelf();precondition(v.dragActive && v.shelf != nil)
    v.closeShelf();precondition(!v.dragActive && v.links.count==1)
    app.fillGames();app.clearShelf()
    precondition(v.links.isEmpty)
    print("PASS 3 · HUD, shelf, menu")
}
func verifyAgenda(_ app:App){
    let now=Date()
    var job=Assignment(title:"Toán",due:now.addingTimeInterval(5400))
    precondition(!job.shouldRemind(at:now,game:true) && job.shouldRemind(at:now,game:false))
    job.starred=true;precondition(job.shouldRemind(at:now,game:true))
    job.starred=false
    job.due=now.addingTimeInterval(3600);precondition(!job.shouldRemind(at:now,game:true))
    job.due=now.addingTimeInterval(2700);precondition(job.shouldRemind(at:now,game:true))
    job.baseline=job.due
    precondition(job.change(now) == .remote)
    job.due=now.addingTimeInterval(8000)
    precondition(job.change(now) == .conflict && job.change(job.baseline!) == .local)
    let data=try! JSONEncoder().encode([job])
    let saved=try! JSONDecoder().decode([Assignment].self,from:data)
    precondition(saved.first?.id==job.id)
    let agenda=app.agenda
    agenda.tasks=[job];agenda.tasks[0].eventID="missing"
    agenda.reconcile(0)
    precondition(agenda.tasks.count==1 && agenda.status[job.id] != nil)
    agenda.tasks[0].unlink()
    app.fillStudy()
    precondition(app.studyMenu.items.count>=3)
    print("PASS 4 · 90/60/45, star, local, remote, conflict, round trip, missing")
    RunLoop.current.run(until:Date().addingTimeInterval(1.9))
    precondition(!app.island.hudVisible)
    print("PASS 5 · HUD reset")
}
func verifyPins() throws {
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:folder)}
    try Pins(directory:folder).update{$0.append("Chào Mây")}
    let loaded=try Pins(directory:folder).read()
    precondition(loaded==["Chào Mây"])
    try Pins(directory:folder).update{$0.removeAll()}
    let after=try Pins(directory:folder).read()
    precondition(after.isEmpty)
    print("PASS 3 · pins saved, reopened, removed")
}
func verify601(_ v:Island){
    let album=Song(title:"Duniverse - Tại Sao Em Buông | TÌM THẤY NHAU ALBUM",artist:"Duniverse",duration:177.621)
    precondition(MatchKey(album,yt:true).auto)
    let track=Song(title:"Nghe kể năm 90s | Ân ngờ ft. Suzie MK [ EP: Này Hay ]",artist:"Ân Ngờ",duration:235.101)
    precondition(MatchKey(track,yt:true).auto)
    v.accept(track)
    let sheet=Island.Sheet(timed:[],words:(0..<40).map{"Câu thử "+String($0)},source:"LRCLIB")
    v.applySheet(sheet)
    v.alignVoice(14.25)
    v.finishFallback(sheet)
    precondition(v.voiceStart==14.25 && v.lines.first?.0==14.25)
    v.beginGap(55)
    let n=v.gapNext!
    v.resumeLyrics(69.2)
    precondition(abs(v.lines[n].0-69.2)<0.001 && v.gapAt==nil)
    precondition(zip(v.lines,v.lines.dropFirst()).allSatisfy{$0.0.0<$0.1.0})
    v.applySheet(.init(timed:[(12,"A"),(15,"B")],words:["A","B"],source:"LRCLIB"))
    precondition(!v.estimated && v.lines.first?.0==12)
    print("PASS 6.0.1 · album, ft, onset, gap, timed replacement")
}
func verify61(_ app:App){
    let v=app.island
    let ost=Song(title:"Nếu Em Không Là (Bò Sữa Bay OST) - Mounter x Nguyễn Hùng ft. PiaLinh | Official MV",artist:"Mounter",duration:265.801)
    let match=MatchKey(ost,yt:true)
    precondition(match.track=="Nếu Em Không Là" && match.score(["trackName":"Nếu Em Không Là - Bò Sữa Bay Original Soundtrack","artistName":"Nguyễn Hùng, PiaLinh, Mounter","duration":265.0,"syncedLyrics":"test"],ost)>0)
    let domain="local.may.tests."+UUID().uuidString
    let db=UserDefaults(suiteName:domain)!
    defer{db.removePersistentDomain(forName:domain);v.testTimingDB=nil}
    v.testTimingDB=db
    v.chrome=true;v.voiceEnabled=true
    var song=Song(title:"Cảm Ơn - MCK",artist:"MCK // Nger",url:"https://i.ytimg.com/vi/abcdefghijk/mqdefault.jpg",duration:510)
    precondition(MatchKey(song,yt:true).auto)
    v.accept(song);v.lyricsOn=true
    let sheet=Island.Sheet(timed:[],words:(0..<70).map{"Test line "+String($0)},source:"LRCLIB")
    v.applySheet(sheet)
    v.firstPending=true
    v.receiveVoice("start",song.sampledAt+125)
    precondition(v.firstVocal==125)
    v.beginGap(170);let next=v.gapNext!
    v.resumeLyrics(308)
    precondition(v.lines[next].0==308)
    v.beginGap(346);let next2=v.gapNext!
    v.resumeLyrics(402)
    precondition(abs(v.lines[next2].0-402)<0.001)
    let key=v.timingKey!
    v.rememberTiming(complete:true)
    v.earlyOnset=nil;v.applySheet(sheet)
    precondition(v.voiceStart==125 && v.timingComplete && v.voiceRanges.count==2)
    precondition(v.knownRest(at:275)?.2==next && v.knownRest(at:308)==nil && v.knownRest(at:390)?.2==next2)
    precondition(zip(v.lines,v.lines.dropFirst()).allSatisfy{$0.0.0<$0.1.0})
    song.title="New title";precondition(VideoTiming.key(song,sheet)==key)
    var other=sheet;other.words[0]="changed"
    precondition(VideoTiming.key(song,other) != key)
    song.url="https://i.ytimg.com/vi/abcdefghijZ/mqdefault.jpg"
    v.accept(song);v.lyricsOn=true;v.applySheet(sheet)
    precondition(v.voiceStart==nil && v.voiceRanges.isEmpty && !v.timingComplete)
    song.mixedAudio=true;v.accept(song);v.alignVoice(13)
    precondition(VideoTiming.load(v.timingKey!,from:db)==nil)
    for i in 1...84 {VideoTiming.write(VideoTiming(onset:12),key:"test"+String(i),to:db)}
    precondition(db.stringArray(forKey:"timing61.index")?.count==80 && VideoTiming.load(key,from:db)==nil)
    func fixture(_ json:String)->Song {
        let list=NSAppleEventDescriptor.list()
        for s in ["https://www.youtube.com/watch?v=abcdefghijk","Track",json,"33"]{list.insert(NSAppleEventDescriptor(string:s),at:0)}
        return chromeSong(list).0
    }
    precondition(fixture(#"{"vid":"abcdefghijZ","playing":true}"#).url.isEmpty)
    precondition(fixture(#"{"art":"abcdefghijZ","playing":true}"#).url.isEmpty)
    precondition(fixture(#"{"ad":true,"playing":true}"#).url.isEmpty)
    precondition(fixture(#"{"vid":"abcdefghijk","playing":true}"#).youtubeID=="abcdefghijk")
    var err:NSDictionary?
    precondition(NSAppleScript(source:chromeScript)!.compileAndReturnError(&err))
    print("PASS 6.1 · 125s intro, 138s and 56s gaps, seek, persistence, mixed tabs, ID, ad, revisions, cache")
    if CommandLine.arguments.contains("--live61"){
        let parsed=chromeSong(NSAppleScript(source:chromeScript)!.executeAndReturnError(&err))
        print("Chrome",parsed.0.youtubeID ?? "none",parsed.0.position,parsed.0.duration,parsed.0.mixedAudio,err as Any)
    }
}

func verify7(_ app:App){
    let v=app.island
    v.setOpen(false)
    v.song=Song(title:"Qua miền sao",artist:"An Nhiên",position:54,duration:205)
    v.lines=[(47,"Ta ngồi nghe những vì sao"),(52,"Một vệt sáng ngang trời"),(58,"Rơi vào mắt em thật khẽ")]
    v.lyricsOn=true;v.updateSong()
    v.quick=true;v.setOpen(true)
    precondition(v.height==106 && v.footer.isHidden && v.glassUI.dock.isHidden)
    v.quick=false;v.refresh();v.reshape(true)
    precondition(v.height==360 && !v.footer.isHidden && !v.glassUI.dock.isHidden && !v.lyric.isHidden)
    precondition(v.transport!.frame.minY==v.top+103)
    v.held=true;v.pending?.cancel();CATransaction.flush()
    RunLoop.current.run(until:Date().addingTimeInterval(0.45))
    precondition(!v.transport!.isHidden && v.transport!.alphaValue>0.9)
    precondition(v.expanded && v.window != nil && v.body.opacity==1)
    if CommandLine.arguments.contains("--snapshot7"){
        let capture=Process();capture.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
        capture.arguments=["-x","-l",String(app.panel.windowNumber),"../.build/v8/window.png"]
        try? capture.run();capture.waitUntilExit()
    }
    if let bitmap=v.bitmapImageRepForCachingDisplay(in:v.bounds) {
        v.cacheDisplay(in:v.bounds,to:bitmap)
        try? bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"../.build/v8/home.png"))
    }
    v.reading=true;v.refresh()
    precondition(v.verseOpen && v.height==396 && v.glassUI.dock.isHidden)
    v.reading=false;v.refresh()
    precondition(!v.verseOpen && !v.glassUI.dock.isHidden)
    let n=v.body.sublayers!.count
    for _ in 0..<25 {
        v.setOpen(false)
        precondition(v.surface.sublayers?.isEmpty != false && v.tick==nil && v.backdrop.isHidden)
        v.setOpen(true);v.refresh()
        precondition(v.body.sublayers!.count==n && v.controls.count==3)
    }
    v.setOpen(false)
    print("PASS 7 · quick, home, lyrics, controls, 25 cycles, cleanup")
}
func verify701(){
    let v=Island()
    v.testing=true;v.chrome=true;v.voiceEnabled=true
    let domain="local.may.test."+UUID().uuidString
    let db=UserDefaults(suiteName:domain)!
    defer{db.removePersistentDomain(forName:domain)}
    v.testTimingDB=db
    v.song=Song(title:"Test [Official MV]",artist:"Test",url:"https://i.ytimg.com/vi/123456789AB/mqdefault.jpg",duration:247.441)
    v.lyricsOn=true
    let sample:[(Double,String)]=[(15.95,"(a)"),(18.24,"(b)"),(20.68,"(c)"),(22.83,"(d)"),(24.92,"lead"),(29.84,"next"),(210,"end")]
    let sheet=Island.Sheet(timed:sample,words:sample.map{$0.1},source:"LRCLIB",approximate:true)
    v.applySheet(sheet)
    v.offset=1
    v.alignVoice(6.558);v.beginGap(17.498);v.resumeLyrics(27.058)
    precondition(v.voiceRanges.first?.2==4 && abs(v.lines[4].0+v.learned-27.058)<0.002)
    precondition(v.knownRest(at:22) != nil && v.offset==1)
    v.applySheet(sheet)
    precondition(abs((v.voiceStart ?? 0)-6.558)<0.01 && v.voiceRanges.count==1)
    precondition(Island.videoCut("Track [Official MV]") && !Island.videoCut("AMV"))
    let list=NSAppleEventDescriptor.list()
    let ms=Date().timeIntervalSince1970*1000-230
    for s in ["https://www.youtube.com/watch?v=123456789AB","Track","{\"playing\":true,\"position\":12,\"rate\":1.5,\"measuredMs\":\(ms)}","24"]{list.insert(NSAppleEventDescriptor(string:s),at:0)}
    let sampleTime=chromeSong(list).0.time
    precondition(abs(sampleTime-12.345)<0.12)
    print("PASS 7.0.1 · Chrome delay at 1.5x, manual offset, MV intro, lead return and timing restore")
}
func verify71(){
    let lines:[(Double,String)]=[(10,"Đêm xanh có gió bay qua"),(18,"cơn mưa rơi bên trời"),(23,"câu ca xa thật xa"),(57,"cơn mưa rơi bên trời"),(85,"Màu nắng mới lấp lánh giữa sân")]
    var ear=LyricEar()
    ear.prepare(lines)
    func run(_ words:String,_ start:Double,_ step:Double=0.57,_ rough:Bool=true){
        for (i,word) in MatchKey.norm(words).split(separator:" ").enumerated(){
            _=ear.hear(String(word),at:start+Double(i)*step,lines:lines,learned:0,duration:260,rough:rough)
        }
    }
    run("xanh",10)
    precondition(ear.last==nil)
    run("cơn mưa rơi bên trời",40)
    precondition(ear.last==nil)
    ear.resetSegment()
    run("Màu nắng mới lấp lánh giữa sân",181,0.8)
    precondition(ear.last?.line==4 && abs(ear.shift-96)<1)
    precondition(ear.stamps[4]?.first?.start==0 && ear.stamps[4]?.last?.start=="Màu nắng mới lấp lánh giữa ".utf16.count)
    ear.resetSegment()
    run("cơn mưa rơi bên trời",57.5,1)
    precondition(ear.last?.line==3)
    ear.resetSegment()
    run("Màu nắng mới lấp lánh giữa sân",190,0.8,false)
    precondition(ear.last==nil && ear.shift==0)
    ear.prepare(lines);run("đêm xanh có gió bay qua",10,1)
    precondition(ear.last?.line==0 && abs(ear.shift)<0.2)
    let v=Island()
    v.testing=true;v.song=Song(title:"Bài thử",playing:true,duration:260)
    v.lines=lines;v.lyricsOn=true;v.estimated=true;v.wordsEnabled=true;v.voiceEnabled=true
    precondition(v.listenWords && v.wordLocale=="vi_VN")
    v.song.mixedAudio=true;precondition(!v.listenWords);v.song.mixedAudio=false
    v.song.captionsOn=true;precondition(!v.listenWords);v.song.captionsOn=false
    v.economy=true;precondition(!v.listenWords);v.economy=false
    v.gapAt=24;v.gapNext=3
    v.acceptWord("bWF1",v.song.sampledAt)
    precondition(v.ear.recent.isEmpty)
    v.resumeLyrics(159)
    precondition(v.knownRest(at:140) != nil && v.ear.shift==0)
    v.resetSections();v.ear=LyricEar();v.lines=lines;v.learned=0;v.offset=0
    v.song.position=16
    let base=v.song.sampledAt-16
    v.wordFloor=base
    for (i,w) in ["dem","xanh","co","gio","bay","qua"].enumerated(){
        v.acceptWord(Data(w.utf8).base64EncodedString()[...],base+10+Double(i))
    }
    precondition(v.ear.last?.line==0 && (v.wordStamps(0)?.count ?? 0)>=4)
    v.stopVoice()
    precondition(v.ear.recent.isEmpty && v.ear.tokens.isEmpty)
    v.wordsEnabled=false;precondition(!v.listenWords)
    print("PASS 7.1 · timestamp matching, accents, repeated chorus, long rest, privacy, low power")
}

func verify72(){
    let lines=[(10.0,"gió nhẹ trên đường qua rừng xa"),(17.0,"mây xanh trôi giữa trời"),(151.0,"ngày mai bình minh lên")]
    var ear=LyricEar()
    ear.prepare(lines)
    let sample=["gio","nhe","tren","nhieu","duong","qua","rung","xa"].enumerated().map{ LyricEar.Heard(word:$0.element,time:11+Double($0.offset)*0.8) }
    let chosen=ear.align(sample,lines:lines,learned:0)
    precondition(chosen.count==7 && !chosen.contains{$0.word=="nhieu"})
    precondition(ear.align(Array(sample.prefix(3)),lines:lines,learned:0).isEmpty)
    let v=Island()
    v.testing=true;v.song=Song(title:"Test",playing:true,duration:185);v.song.position=20
    v.lines=lines;v.lyricsOn=true;v.estimated=true;v.wordsEnabled=true;v.voiceEnabled=true
    let zero=v.song.sampledAt-20
    let input=sample.map{LyricEar.Heard(word:$0.word,time:zero+$0.time)}
    v.wordFloor=zero+19
    v.acceptSmart(input);precondition(v.ear.last==nil)
    v.wordFloor=zero
    v.acceptSmart(input);precondition(v.ear.last?.line==0 && v.ear.shift>0.1)
    v.ear=LyricEar();v.savedPoints=[.init(line:0,time:11)]
    precondition(v.replayShift()==1)
    v.song.position=120;precondition(v.replayShift()==0)
    v.song.position=20;v.song.mixedAudio=true;v.acceptSmart(input)
    precondition(v.ear.last==nil && v.replayShift()==0)
    var teaser=LyricEar()
    teaser.prepare(lines)
    for (i,w) in ["ngay","mai","binh","minh","len"].enumerated(){
        _=teaser.hear(w,at:5+Double(i),lines:lines,learned:0,duration:185,rough:true)
    }
    precondition(teaser.last==nil && teaser.shift==0)
    var song=Song(title:"Mùa nắng - Hoa Mai x Ánh Dương (Official MV)",artist:"Hoa Mai",playing:true,duration:210)
    song.url="https://i.ytimg.com/vi/abcdefghi12/hqdefault.jpg"
    let row:[String:Any]=["artistName":"Hoa Mai, Ánh Dương","trackName":"Mùa nắng","duration":185.0,"syncedLyrics":(10...20).map{"[00:\($0).00] một ngày"}.joined(separator:"\n")]
    precondition(Island.reference([row],song,MatchKey(song,yt:true),[]) != nil)
    print("PASS 7.2 · Whisper alignment, inserted word, stale buffer, replay expiry, mixed tabs")
}
