func verify8(_ app:App){
    let v=app.island,fx=v.motion
    let capture=CommandLine.arguments.contains("--snapshot8")
    func snap(_ file:String){
        if !capture {return}
        CATransaction.flush()
        RunLoop.current.run(until:Date().addingTimeInterval(0.56))
        let job=Process();job.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
        job.arguments=["-x","-l",String(app.panel.windowNumber),"../.build/v8/"+file+".png"]
        try? job.run();job.waitUntilExit()
    }
    precondition([7,12,17,21,2].map(MotionPrefs.sky)==[0,1,2,3,4])
    v.gaming=false;v.economy=false;v.quick=false;v.reading=false;v.held=true
    v.song=Song(title:"Mây trên biển",artist:"Mẫu giao diện",playing:true,duration:200)
    v.song.position=32;v.song.sampledAt=ProcessInfo.processInfo.systemUptime
    v.lines=[(0,"Bầu trời trong xanh"),(30,"Ngắm những đám mây trôi"),(50,"Một sớm mai")]
    v.lyricsOn=true;v.ignored=false;v.resetSections();v.learned=0;v.offset=0;v.firstPending=false
    v.styleIndex=6;v.updateSong();v.setOpen(true);v.refresh()
    for i in [0,1,6,8,9] {
        v.styleIndex=i;v.startScene(true)
        precondition(!v.surface.sublayers!.isEmpty && v.surface.sublayers!.count<150)
        snap("scene"+String(i))
    }
    for tab in [1,2,3,4,0] {
        fx.page(v,tab);v.refresh()
        precondition((fx.sheet.superlayer != nil)==(tab != 0))
        if tab==1 {snap("study")}
    }
    v.setOpen(false)
    for i in 0...100 {v.volumeHUD(Float(i)/100)}
    precondition(fx.folds.sublayers?.count==9 && fx.folds.transform.m11<0.01 && !fx.folds.isHidden)
    v.volumeHUD(0.42);snap("silk")
    v.volumeHUD(0);precondition(fx.folds.transform.m11==1)
    v.volumeHUD(0.85,light:true);precondition(!fx.sun.isHidden && fx.folds.isHidden);snap("sun")
    v.economy=true;v.volumeHUD(0.25);precondition(fx.folds.animation(forKey:"travel")==nil)
    v.economy=false
    fx.sound(v,0.62);precondition(v.tiny.first!.animation(forKey:"wave")==nil)
    v.hide?.cancel();v.hudVisible=false;v.hud.opacity=0
    v.miniEnabled=true;v.voiceRanges=[(30,48,2)];v.sideLyric()
    precondition(v.sideText.contains("•"))
    v.hideSide()
    print("PASS 8 · five scenes, four pages, 101 rapid keys, mute, dawn, low power, levels, interlude")
}
