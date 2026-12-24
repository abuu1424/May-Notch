import EventKit
var prefs:UserDefaults {UserDefaults.standard}
func enabled(_ key:String)->Bool { !prefs.bool(forKey:"off."+key) }
func dayKey(_ date:Date)->String {
    let d=Calendar.current.dateComponents([.year,.month,.day],from:date)
    return "\(d.year!)-\(d.month!)-\(d.day!)"
}
func completed()->Int {prefs.string(forKey:"studyDate")==dayKey(Date()) ? prefs.integer(forKey:"studyToday") : 0}
func recordStudy(){
    let n=completed()
    prefs.set(dayKey(Date()),forKey:"studyDate")
    prefs.set(n+1,forKey:"studyToday")
    prefs.set(prefs.integer(forKey:"sessions")+1,forKey:"sessions")
}
struct WordStamp {
    let time:Double, start:Int
    static func decode(_ line:String)->(String,[WordStamp]){
        guard line.contains("<") else{return (line,[])}
        var result="", marks=[WordStamp](), tail=line[...]
        while let left=tail.firstIndex(of:"<"),let right=tail[left...].firstIndex(of:">"){
            result += tail[..<left]
            let parts=tail[tail.index(after:left)..<right].split(separator:":")
            if parts.count==2,let m=Double(parts[0]),let s=Double(parts[1]),m>=0,s>=0,s<60,(60*m+s).isFinite {
                marks.append(.init(time:60*m+s,start:result.utf16.count))
            } else {result += tail[left...right]}
            tail=tail[tail.index(after:right)...]
        }
        result += tail
        return (result,marks)
    }
}
struct Loop {
    var a:Double?, b:Double?
    mutating func mark(_ t:Double){
        if b != nil {self=Loop()}
        else if let a,t>=a+1 {b=t}
        else {a=t}
    }
    var label:String {
        guard let a else{return "Đặt điểm A · Lặp đoạn"}
        if let b {return "Tắt lặp  "+Song.stamp(a)+" – "+Song.stamp(b)}
        return "Đặt B · A ở "+Song.stamp(a)
    }
}
extension Island {
    func paintWord(_ index:Int,_ time:Double){
        guard lines.indices.contains(index),let row=rows[index],let value=row.string as? NSAttributedString,
              let marks=wordStamps(index),value.string==lines[index].1 else{return}
        let i=marks.lastIndex{$0.time<=time} ?? -1
        if wordIndex==i{return}
        wordIndex=i
        let styled=NSMutableAttributedString(attributedString:value)
        styled.addAttribute(.foregroundColor,value:NSColor.white,range:NSRange(location:0,length:value.length))
        if i>=0 {
            let end=i+1<marks.count ? marks[i+1].start : value.length
            if end<=value.length && end>marks[i].start {
                styled.addAttribute(.foregroundColor,value:mint,range:NSRange(location:marks[i].start,length:end-marks[i].start))
            }
        }
        row.string=styled
    }
    func scheduleLoop(){
        loopTimer?.invalidate()
        guard let b=segment.b,let a=segment.a,song.playing,song.rate>0,!testing else{return}
        let key=sheetID
        loopTimer=Timer.scheduledTimer(withTimeInterval:max(busy ? 0.15 : 0.03,(b-song.time)/song.rate),repeats:false){[weak self] _ in
            guard let v=self,v.sheetID==key,v.song.playing,v.segment.a==a,v.segment.b==b else{return}
            if v.busy || v.song.time<b-0.02 {v.scheduleLoop();return}
            v.pinnedTab=v.tabID
            v.pinUntil=Date().addingTimeInterval(4)
            v.sync(v.chrome ? "seek:"+String(a) : "set player position to "+String(a))
        }
    }
    func studyBar(){
        guard let deadline,!expanded,!gaming,!hudVisible,enabled("study") else{studyLine.isHidden=true;peek.isHidden=true;return}
        if studyLine.superlayer==nil {
            box(layer!,studyLine,0,0,1,2,mint,1)
            text(layer!,peek,0,0,19,12,.white,"🐱",true)
        }
        let start=200-gap/2-wingWidth+10
        let fraction=max(0,min(1,1-deadline.timeIntervalSinceNow/1500))
        studyLine.isHidden=false
        studyLine.frame=CGRect(x:start,y:top-2,width:max(2,(wingWidth*2+gap-20)*fraction),height:2)
        peek.frame=CGRect(x:start-6,y:top/2-9,width:19,height:18)
        peek.isHidden = !enabled("cat") || reduced || wingWidth<55 || Int(1500*fraction)%120>7
        peek.string=night ? "💤":"🐱"
    }
}

final class ShelfItem:NSButton,NSDraggingSource {
    var link:URL!
    override func mouseDragged(with event:NSEvent){
        let item=NSDraggingItem(pasteboardWriter:link as NSURL)
        item.setDraggingFrame(bounds,contents:image ?? NSImage(size:bounds.size))
        beginDraggingSession(with:[item],event:event,source:self)
    }
    override func mouseDown(with event:NSEvent){
        guard let next=window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]) else{return}
        if next.type == .leftMouseDragged {mouseDragged(with:next)}
        else {NSPasteboard.general.clearContents();NSPasteboard.general.writeObjects([link as NSURL])}
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation{.copy}
}
func floating(_ width:CGFloat,_ height:CGFloat)->NSPanel {
    let p=NSPanel(contentRect:NSRect(x:0,y:0,width:width,height:height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    p.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+2)
    p.isOpaque=false;p.backgroundColor = .clear;p.hidesOnDeactivate=false
    p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
    let glass=NSVisualEffectView(frame:p.contentView!.bounds)
    glass.material = .hudWindow;glass.state = .active;glass.appearance=NSAppearance(named:.darkAqua)
    glass.wantsLayer=true;glass.layer?.cornerRadius=16;glass.layer?.masksToBounds=true
    p.contentView=glass
    return p
}
extension Island {
    func place(_ p:NSPanel){
        guard let screen=window?.screen else{return}
        p.setFrameTopLeftPoint(NSPoint(x:screen.frame.midX-p.frame.width/2,y:screen.frame.maxY-top-5))
        p.orderFrontRegardless()
    }
    func notify(_ message:String,critical:Bool=false){
        guard !sideSleeping,!dragActive,(!gaming || critical) else{return}
        if expanded && !critical {
            if message.contains("sạc") || message.contains("tai nghe") {motion.event(self,glassUI.dock,message.contains("sạc") ? "bolt.fill":"airpods")}
            return
        }
        if expanded && critical {setOpen(false)}
        toast?.orderOut(nil)
        let p=floating(312,36)
        p.ignoresMouseEvents=true
        let label=NSTextField(labelWithString:message)
        label.frame=NSRect(x:31,y:8,width:267,height:20)
        label.lineBreakMode = .byTruncatingTail;label.alignment = .center
        label.font = .systemFont(ofSize:14,weight:.medium);label.textColor = .white
        p.contentView?.addSubview(label);toast=p;place(p)
        let image = message.contains("sạc") ? "bolt.fill":message.contains("tai nghe") ? "airpods":message.contains("sao chép") ? "doc.on.doc.fill":"sparkles"
        motion.event(self,p.contentView?.layer,image)
        DispatchQueue.main.asyncAfter(deadline:.now()+4){[weak self,weak p] in
            p?.orderOut(nil)
            if self?.toast===p {self?.toast=nil}
        }
    }
    @objc func closeShelf(){shelf?.orderOut(nil);shelf=nil;dragActive=false;setOpen(false)}
    func showShelf(){
        guard enabled("shelf") else{return}
        pending?.cancel();setOpen(false);toast?.orderOut(nil);dragActive=true
        shelf?.orderOut(nil)
        let p=floating(340,CGFloat(52+links.count*36))
        shelf=p
        let header=NSTextField(labelWithString:links.isEmpty ? "Thả tệp hoặc liên kết lên notch" : "Kéo sang ứng dụng khác · Bấm để chép")
        let y=p.frame.height-36
        header.frame=NSRect(x:16,y:y,width:288,height:22)
        p.contentView?.addSubview(header)
        let done=NSButton(title:"×",target:self,action:#selector(closeShelf))
        done.frame=NSRect(x:302,y:y,width:30,height:25);p.contentView?.addSubview(done)
        for (i,url) in links.enumerated(){
            let b=ShelfItem(frame:NSRect(x:12,y:y-36*CGFloat(i+1),width:316,height:32))
            b.link=url;b.title=url.isFileURL ? url.lastPathComponent : url.absoluteString
            b.image=NSImage(systemSymbolName:url.isFileURL ? "doc":"link",accessibilityDescription:nil)
            b.imagePosition = .imageLeading;b.lineBreakMode = .byTruncatingMiddle
            b.bezelStyle = .rounded;p.contentView?.addSubview(b)
        }
        place(p)
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        guard enabled("shelf"),small.contains(convert(sender.draggingLocation,from:nil)) else{return []}
        showShelf();return .copy
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation{
        if !small.contains(convert(sender.draggingLocation,from:nil)){if dragActive{closeShelf()};return []}
        return dragActive ? .copy : draggingEntered(sender)
    }
    override func draggingExited(_ sender:NSDraggingInfo?){if links.isEmpty{closeShelf()}}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
        guard dragActive,let urls=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self]) as? [URL] else{closeShelf();return false}
        let valid=urls.filter{$0.isFileURL || ["http","https"].contains($0.scheme ?? "")}
        guard !valid.isEmpty else{closeShelf();return false}
        for url in valid where !links.contains(url){links.append(url)}
        links=Array(links.suffix(8));showShelf();return true
    }
}
extension App {
    @discardableResult func item(_ menu:NSMenu,_ name:String,_ fn:Selector,_ arg:Any?=nil)->NSMenuItem {
        let it=menu.addItem(withTitle:name,action:fn,keyEquivalent:"")
        it.target=self;it.representedObject=arg;return it
    }
    func child(_ menu:NSMenu,_ title:String)->NSMenu {
        let m=NSMenu(title:title)
        menu.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu=m
        return m
    }
    func menuDidClose(_ menu:NSMenu){
        if menu===pinMenu {DispatchQueue.main.async{menu.removeAllItems()}}
    }
    func extras(_ menu:NSMenu){
        let tools=child(menu,"Mây 8 · Tiện ích")
        for (key,name) in [("cat","Mướp"),("study","Phiên học"),("night","Mướp ngủ · 22h – 6h"),("devices","Pin và tai nghe"),("shelf","Khay kéo thả"),("pins","Ghim văn bản"),("game","Giảm tải khi chơi game"),("remind","Nhắc lịch và bài tập")]{
            item(tools,name,#selector(toggleExtra),key).state=enabled(key) ? .on:.off
        }
        let goal=child(tools,"Mục tiêu mỗi ngày")
        for n in [1,2,3,4,6,8]{item(goal,"\(n) phiên",#selector(setGoal),n).state=(prefs.object(forKey:"goal") as? Int ?? 4)==n ? .on:.off}
        gameMenu=child(tools,"Chọn ứng dụng trò chơi")
        gameMenu.delegate=self
        pinMenu=child(menu,"Ghim riêng tư")
        pinMenu.delegate=self
        item(menu,"Mở khay tạm",#selector(openShelf))
        item(menu,"Dọn khay tạm",#selector(clearShelf))
        studyMenu=child(menu,"Lịch học và bài tập")
        studyMenu.delegate=self
    }
    @objc func openShelf(){island.showShelf()}
    @objc func clearShelf(){island.links=[];island.closeShelf()}
    @objc func toggleExtra(_ it:NSMenuItem){
        let key=it.representedObject as! String
        prefs.set(enabled(key),forKey:"off."+key)
        it.state=enabled(key) ? .on:.off
        if key=="shelf" && !enabled(key){clearShelf()}
        if key=="study" && !enabled(key){island.alarm?.invalidate();island.deadline=nil}
        balance();island.animate()
    }
    @objc func setGoal(_ it:NSMenuItem){
        prefs.set(it.representedObject,forKey:"goal")
        it.menu?.items.forEach{$0.state=($0===it) ? .on:.off}
    }
    var games:[String]{prefs.stringArray(forKey:"games") ?? []}
    @objc func toggleGame(_ it:NSMenuItem){
        let id=it.representedObject as! String
        prefs.set(games.contains(id) ? games.filter{$0 != id} : games+[id],forKey:"games")
        balance()
    }
    @objc func chooseGame(){
        let p=NSOpenPanel();p.allowedContentTypes=[.application];p.directoryURL=URL(fileURLWithPath:"/Applications")
        NSApp.activate(ignoringOtherApps:true)
        p.begin{[weak self] response in
            guard response == .OK,let url=p.url,let id=Bundle(url:url)?.bundleIdentifier,let self,!self.games.contains(id) else{return}
            prefs.set(self.games+[id],forKey:"games");self.balance()
        }
    }
    func fillGames(){
        gameMenu.removeAllItems()
        item(gameMenu,"Chọn trò chơi…",#selector(chooseGame))
        for id in games {item(gameMenu,id,#selector(toggleGame),id).state = .on}
    }
    func fillPins(){
        pinMenu.removeAllItems()
        guard enabled("pins") else{return}
        item(pinMenu,"Ghim văn bản vừa sao chép",#selector(pinText))
        for text in (try? Pins().read()) ?? [] {
            let m=child(pinMenu,String(text.prefix(44)).replacingOccurrences(of:"\n",with:" "))
            item(m,"Sao chép",#selector(copyText),text)
            item(m,"Xóa ghim",#selector(removeText),text)
        }
    }
    @objc func pinText(){
        let pb=NSPasteboard.general
        guard pb.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) != true,
              let s=pb.string(forType:.string),!s.isEmpty,s.utf8.count<=65536 else{NSSound.beep();return}
        do {try Pins().update{if !$0.contains(s){$0.insert(s,at:0)}}}
        catch {NSSound.beep()}
    }
    @objc func copyText(_ it:NSMenuItem){
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(it.representedObject as! String,forType:.string)
    }
    @objc func removeText(_ it:NSMenuItem){
        let text=it.representedObject as! String
        do {try Pins().update{$0.removeAll{$0==text}}} catch {NSSound.beep()}
    }
    func balance(){
        let v=island, hour=Calendar.current.component(.hour,from:Date())
        let game=enabled("game") && games.contains{!NSRunningApplication.runningApplications(withBundleIdentifier:$0).isEmpty}
        let night=enabled("night") && (hour>=22 || hour<6)
        let power=ProcessInfo.processInfo
        var low=false
        let info=IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let ac=IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String == "AC Power"
        let pct=Int(battery().filter{$0.isNumber}) ?? 100
        low = !ac && pct<=20
        if enabled("devices"){
            if low && !wasLow {v.notify("Pin còn \(pct)% · Cắm sạc nhé",critical:true)}
            else if let prev=lastAC,prev != ac {v.notify(ac ? "Đã cắm sạc · \(pct)%" : "Đang dùng pin · \(pct)%")}
        }
        lastAC=ac;wasLow=low
        let eco=low || power.isLowPowerModeEnabled || power.thermalState.rawValue>=2
        if game != v.gaming || eco != v.economy || night != v.night {
            v.gaming=game;v.economy=eco;v.night=night
            if game {v.phone.clear();v.stopVoice();v.toast?.orderOut(nil);v.closeShelf()}
            else {v.updateVoice()}
            v.startScene(v.expanded);v.reshape(v.expanded);v.animate();v.sideLyric()
        }
        v.studyBar()
        if v.expanded && v.motion.opt.autoLight && MotionPrefs.sky(hour) != v.motion.phase && [0,1,6,8,9].contains(v.styleIndex) && v.motion.opt.scenery {v.startScene(true)}
    }
    func outputChanged(){
        let id=island.sound.device
        var a=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyTransportType,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        var size:UInt32=4,t:UInt32=0
        guard AudioObjectGetPropertyData(id,&a,0,nil,&size,&t)==0 else{return}
        var jack:UInt32=0
        a.mSelector=kAudioDevicePropertyJackIsConnected;a.mScope=kAudioDevicePropertyScopeOutput
        AudioObjectGetPropertyData(id,&a,0,nil,&size,&jack)
        let bt=t==kAudioDeviceTransportTypeBluetooth || t==kAudioDeviceTransportTypeBluetoothLE || jack==1
        if enabled("devices"),let prev=lastBT,prev != bt {island.notify(bt ? "Đã kết nối tai nghe hoặc loa":"Đã ngắt tai nghe hoặc loa")}
        lastBT=bt
    }
    func beginExtras(){
        island.registerForDraggedTypes([.fileURL,.URL])
        island.sound.route={ [weak self] in self?.outputChanged() }
        outputChanged();balance()
        Timer.scheduledTimer(withTimeInterval:1.1,repeats:true){[weak self] _ in
            if let v=self?.island,!v.economy {v.motion.paste(v)}
        }.tolerance=0.3
        for event in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.screensDidWakeNotification]{
            NSWorkspace.shared.notificationCenter.addObserver(forName:event,object:nil,queue:.main){[weak self] _ in self?.balance()}
        }
        Timer.scheduledTimer(withTimeInterval:10,repeats:true){[weak self] _ in self?.balance()}.tolerance=2
    }
}

struct Pins {
    let file:URL
    init(directory:URL=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("local.may.notch")){
        file=directory.appendingPathComponent("Pins.json")
    }
    func read() throws->[String]{
        if !FileManager.default.fileExists(atPath:file.path){return []}
        return try JSONDecoder().decode([String].self,from:Data(contentsOf:file))
    }
    func update(_ change:(inout [String])->Void) throws {
        var values=try read()
        change(&values)
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(values).write(to:file,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:file.path)
    }
}
