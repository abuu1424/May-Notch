import Cocoa

final class GlassUI:NSObject {
    var density:CGFloat = min(0.95,max(0.18,(prefs.object(forKey:"density7") as? Double ?? 0.32)))
    var radius:CGFloat = min(44,max(16,prefs.object(forKey:"radius7") as? Double ?? 44))
    var fontSize:CGFloat = min(19,max(12,prefs.object(forKey:"font7") as? Double ?? 15))
    let track=CALayer(), card=CALayer(), dock=CALayer(), halo=CAGradientLayer()
    let previous=CATextLayer(), left=CATextLayer(), right=CATextLayer(), fold=CALayer(), pin=CALayer()
    weak var owner:Island?
    var layoutKey="", lastCue="", lastStyle=""
    func clear(){
        layoutKey="";lastCue="";lastStyle=""
        halo.removeFromSuperlayer()
    }
    // Rasterize once at Retina resolution instead of animating individual pixels.
    func kitten(_ pose:Int=0)->CGImage? {
        let image=NSImage(size:NSSize(width:96,height:96),flipped:true){_ in
            let gold=NSColor.orange, ink=NSColor(red:0.22,green:0.11,blue:0.14,alpha:1)
            let milk=NSColor(red:1,green:0.94,blue:0.82,alpha:1)
            func oval(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:NSColor){
                c.setFill();NSBezierPath(ovalIn:NSRect(x:x,y:y,width:w,height:h)).fill()
            }
            func shape(_ points:[(Int,Int)],_ color:NSColor){
                let p=NSBezierPath()
                for (i,a) in points.enumerated(){
                    let pt=NSPoint(x:a.0,y:a.1)
                    if i==0 {p.move(to:pt)} else {p.line(to:pt)}
                }
                p.close();color.setFill();p.fill()
            }
            oval(7,7,82,76,.systemIndigo); oval(10,10,76,76,.systemTeal)
            for x in [15,55] {
                shape([(x,32),(x+2,3),(x+26,20)],gold)
                shape([(x+5,24),(x+6,10),(x+16,19)],.systemPink)
            }
            oval(10,15,76,60,gold);oval(14,32,68,43,milk)
            for x in [26,58] {
                if pose==1 || pose==2 {oval(x,45,12,3,ink)}
                else {oval(x,39,12,15,ink);oval(x+2,40,5,5,.white)}
                oval(x-2,55,13,5,.systemPink)
            }
            for x in [3,79] {oval(x,34,14,27,.systemIndigo);oval(x+3,38,8,17,.cyan)}
            oval(44,51,8,5,ink);oval(45,56,6,pose==2 ? 12:5,.systemPink)
            if pose==3 {
                shape([(10,28),(20,9),(44,2),(70,8),(86,28)],.systemYellow)
                oval(7,22,83,10,.systemOrange)
            } else if pose==4 {
                for x in [32,64] {shape([(x,38),(x+3,44),(x+8,46),(x+2,48),(x,54),(x-2,48),(x-8,46),(x-2,44)],.systemYellow)}
            }
            for x in [37,46,55] {oval(x,16,4,10,.systemBrown)}
            shape([(15,66),(48,74),(81,66),(79,88),(48,95),(17,88)],.systemTeal)
            shape([(18,67),(46,74),(46,91),(20,86)],.systemMint)
            oval(10,69,15,13,milk);oval(71,69,15,13,milk)
            return true
        }
        return image.cgImage(forProposedRect:nil,context:nil,hints:nil)
    }
    func install(_ v:Island){
        owner=v;clear()
        halo.type = .radial;halo.bounds=CGRect(x:0,y:0,width:192,height:192)
        halo.position=CGPoint(x:340,y:90)
        halo.startPoint=CGPoint(x:0.5,y:0.5);halo.endPoint=CGPoint(x:1,y:1)
        halo.colors=[NSColor.white.withAlphaComponent(0.14).cgColor,NSColor.clear.cgColor]
        v.box(v.body,card,30,146,340,98,NSColor(white:0.025,alpha:0.38),23)
        card.borderWidth=0.7;card.borderColor=NSColor.white.withAlphaComponent(0.22).cgColor
        v.body.insertSublayer(card,below:v.lyric)
        v.text(v.body,previous,46,155,308,13,v.gray)
        v.text(v.body,left,35,82,65,11,.white)
        v.text(v.body,right,302,82,63,11,.white);right.alignmentMode = .right
        v.box(v.body,fold,36,-v.top+9,16,14);v.icon(fold,"chevron.down")
        v.box(v.body,pin,345,-v.top+8,15,15);v.icon(pin,"pin")
        dock.sublayers=nil
        v.box(v.body,dock,29,299,342,49,NSColor(white:0.1,alpha:0.23),24)
        v.glint(dock)
        for (i,title) in ["Nhạc","Học tập","Khay","Lịch","Cài đặt"].enumerated(){
            let x=CGFloat(i)*67+4
            if i==0 {
                let select=CALayer();select.name="selected8"
                v.box(dock,select,x,4,66,41,NSColor.white.withAlphaComponent(0.17),21);v.glint(select)
            }
            let sym=CALayer()
            v.box(dock,sym,x+25,8,16,16)
            v.icon(sym,["music.note","timer","tray","calendar","slider.horizontal.3"][i])
            v.text(dock,CATextLayer(),x,26,66,10,.white,title,true)
        }
        track.backgroundColor=NSColor.white.withAlphaComponent(0.28).cgColor
        v.cover.borderWidth=0.8;v.cover.borderColor=NSColor.white.withAlphaComponent(0.38).cgColor
    }
    func update(_ v:Island,_ t:Double,_ currentText:String){
        let home = !v.quick && !v.verseOpen
        let key="\(home) \(v.quick) \(v.held) \(v.ignored)"
        if layoutKey != key {
            if !layoutKey.isEmpty && !v.reduced {
                v.motion.pulse(v.titleText,"transform.translation.x",[15,0],0.32)
                v.motion.pulse(v.cover,"transform.scale",[0.86,1],0.32)
                v.motion.pulse(card,"opacity",[0.15,1],0.32)
            }
            layoutKey=key
            for item in [dock,card,left,right,previous] {item.isHidden = !home}
            v.footer.isHidden=v.quick
            v.footer.setAffineTransform(CGAffineTransform(translationX:0,y:home ? 86 : v.tall))
            v.cover.frame=CGRect(x:35,y:6,width:home ? 59:68,height:home ? 59:68)
            v.titleText.frame=CGRect(x:home ? 108:118,y:home ? 13:4,width:home ? 211:202,height:24)
            v.artistText.frame=CGRect(x:home ? 108:118,y:home ? 37:26,width:home ? 211:243,height:20)
            for b in v.bars {b.frame.origin.y=home ? 26 : 6}
            v.transport?.setFrameOrigin(CGPoint(x:home ? 132:111,y:v.top+(home ? 103:48)))
            track.frame.origin.y=home ? 75 : 90
            v.badge.isHidden=home
            v.icon(pin,v.held ? "pin.fill":"pin")
            v.icon(fold,v.verseOpen ? "chevron.left":"chevron.down")
        }
        v.lyricsButton.isHidden=home || v.ignored
        v.lyricsPill.isHidden=home || v.ignored
        v.lyric.isHidden = !home
        v.nextLine.isHidden = !home
        guard home else{return}
        v.fill.frame.origin.y=75
        left.string=Song.stamp(t);right.string=Song.stamp(v.song.duration)
        let now=t+v.offset-v.displayShift
        let idx=v.lines.lastIndex{$0.0<=now+0.025} ?? -1
        let timed=v.lyricsOn && idx>=0 && !v.waitingForVoice && v.previewText.isEmpty
        let gap=timed && v.knownRest(at:t) != nil
        let current=gap ? "♫  Nhạc dạo" : currentText
        previous.string=timed && !gap && idx>0 ? v.lines[idx-1].1 : (v.lyricsButton.string as? String ?? "")
        let mark=timed && !gap ? v.wordStamps(idx)?.lastIndex(where:{$0.time<=now}) : nil
        let style="\(fontSize) \(idx) \(mark ?? -1)"
        guard lastCue != current || lastStyle != style else{return}
        lastStyle=style
        let size=fontSize+3
        let font=NSFont.systemFont(ofSize:size,weight:.bold)
        let multiline=(current as NSString).size(withAttributes:[.font:font]).width>307
        let chosen=multiline ? NSFont.systemFont(ofSize:min(15,fontSize),weight:.semibold):font
        v.lyric.alignmentMode = .left;v.nextLine.alignmentMode = .left
        v.lyric.font=chosen;v.lyric.fontSize=chosen.pointSize
        v.lyric.isWrapped=multiline
        v.lyric.frame=CGRect(x:46,y:multiline ? 176:181,width:307,height:multiline ? 39:28)
        v.nextLine.frame=CGRect(x:46,y:multiline ? 218:214,width:307,height:19)
        let styled=NSMutableAttributedString(string:current,attributes:[.foregroundColor:NSColor.white,.font:chosen])
        if timed && !gap,let marks=v.wordStamps(idx),let k=marks.lastIndex(where:{$0.time<=now}){
            let end=k+1<marks.count ? marks[k+1].start : styled.length
            if end<=styled.length && end>0 {styled.addAttribute(.foregroundColor,value:v.mint,range:NSRange(location:0,length:end))}
        }
        v.lyric.string=styled
        if current != lastCue && !v.reduced {
            let slide=CABasicAnimation(keyPath:"transform.translation.y")
            slide.fromValue=5;slide.toValue=0;slide.duration=0.23
            slide.timingFunction=CAMediaTimingFunction(name:.easeOut)
            v.lyric.add(slide,forKey:"cue")
        }
        lastCue=current
    }
    func navigate(_ v:Island,_ p:CGPoint){
        guard dock.frame.contains(CGPoint(x:p.x,y:p.y-v.top)) else{return}
        if !v.reduced {v.motion.pulse(dock,"transform.scale",[1,0.96,1],0.24)}
        let tab=Int((p.x-33)/67)
        guard (0...4).contains(tab) else{return}
        v.motion.page(v,tab)
    }
    func menu(_ v:Island,_ p:CGPoint,_ index:Int){
        guard let app=NSApp.delegate as? App else{return}
        switch index{
        case 1:
            let menu=NSMenu()
            let focus=menu.addItem(withTitle:v.deadline==nil ? "Bắt đầu 25 phút":"Dừng phiên học",action:#selector(Island.toggleFocus),keyEquivalent:"")
            focus.target=enabled("study") ? v:nil
            if !enabled("study"){focus.action=nil}
            let goals=app.child(menu,"Đã học "+String(completed())+" phiên · Đặt mục tiêu")
            for n in [1,2,3,4,6,8]{app.item(goals,"\(n) phiên",#selector(App.setGoal),n).state=(prefs.object(forKey:"goal") as? Int ?? 4)==n ? .on:.off}
            menu.popUp(positioning:nil,at:p,in:v)
        case 2: if enabled("shelf"){v.showShelf()}
        case 3: app.studyMenu.popUp(positioning:nil,at:p,in:v)
        case 4: app.showPreferences()
        default:break
        }
    }
    let theme=NSPopUpButton(), densityControl=NSSlider(), radiusControl=NSSlider(), fontControl=NSSlider()
    func settings(_ view:NSView,_ v:Island){
        let fx=NSButton(title:"Hiệu ứng…",target:v.motion,action:#selector(Motion8.open))
        fx.frame=CGRect(x:21,y:494,width:136,height:28);view.addSubview(fx)
        
        theme.addItems(withTitles:["Cực quang","Đêm sao","Bong bóng","Theo ảnh bìa","Nguyên bản","Hoàng hôn","Đại dương","Sakura","Thành phố mưa","Đồi cỏ"])
        theme.selectItem(at:v.styleIndex)
        theme.frame=NSRect(x:165,y:495,width:210,height:26)
        theme.target=self;theme.action=#selector(change);view.addSubview(theme)
        for (i,s) in [densityControl,radiusControl,fontControl].enumerated(){
            let y=CGFloat(460-35*i)
            let name=["Độ đậm kính","Bo góc","Cỡ lời nhạc"][i]
            let label=NSTextField(labelWithString:name)
            label.frame=CGRect(x:22,y:y,width:140,height:21);view.addSubview(label)
            s.frame=CGRect(x:168,y:y,width:205,height:23)
            s.minValue=[18,16,12][i];s.maxValue=[95,44,19][i];s.doubleValue=[density*100,radius,fontSize][i]
            s.target=self;s.action=#selector(change);s.isContinuous=true;s.setAccessibilityLabel(name)
            view.addSubview(s)
        }
        let slot=NSPopUpButton(frame:NSRect(x:20,y:340,width:110,height:29))
        slot.addItems(withTitles:["Bộ 1","Bộ 2","Bộ 3","Bộ 4"])
        slot.tag=777;view.addSubview(slot)
        for (i,title) in ["Lưu bộ này","Áp dụng"].enumerated(){
            let button=NSButton(title:title,target:self,action:#selector(preset(_:)))
            button.tag=i;button.frame=NSRect(x:138+i*120,y:340,width:115,height:30);view.addSubview(button)
        }
    }
    @objc func preset(_ sender:NSButton){
        let slot=(sender.superview?.viewWithTag(777) as? NSPopUpButton)?.indexOfSelectedItem ?? 0
        let key="savedGlass7."+String(slot)
        if sender.tag==0 {
            owner?.motion.opt.save(key+".fx")
            prefs.set([theme.indexOfSelectedItem,densityControl.integerValue,radiusControl.integerValue,fontControl.integerValue],forKey:key)
        } else if let data=prefs.array(forKey:key) as? [Int],data.count==4,theme.itemArray.indices.contains(data[0]){
            if prefs.data(forKey:key+".fx") != nil,let fx=owner?.motion {
                fx.panel?.close();fx.panel=nil;fx.opt=MotionPrefs.read(key+".fx");fx.apply()
            }
            theme.selectItem(at:data[0]);densityControl.integerValue=data[1];radiusControl.integerValue=data[2];fontControl.integerValue=data[3];change()
        } else {NSSound.beep()}
    }
    @objc func change(){
        guard let v=owner else{return}
        let redraw=v.styleIndex != theme.indexOfSelectedItem || v.opacityIndex != 0
        v.styleIndex=theme.indexOfSelectedItem;v.opacityIndex=0
        density=densityControl.doubleValue/100;radius=radiusControl.doubleValue;fontSize=fontControl.doubleValue
        prefs.set(density,forKey:"density7");prefs.set(radius,forKey:"radius7");prefs.set(fontSize,forKey:"font7")
        prefs.set(v.styleIndex,forKey:"MayBackground7");prefs.set(0,forKey:"MayGlass7")
        if #available(macOS 26,*),let g=v.material as? NSGlassEffectView {g.cornerRadius=radius}
        v.skyState=""
        if !v.expanded {v.setOpen(true)}
        else if redraw {v.startScene(true)}
        else if v.transparent {v.shell.fillColor=NSColor(white:0.012,alpha:density).cgColor}
        v.reshape(true);v.refresh()
        v.pending?.cancel()
        let close=DispatchWorkItem{[weak v] in
            if let v,!v.held,!v.inside(v.activeRect){v.setOpen(false)}
        }
        v.pending=close;DispatchQueue.main.asyncAfter(deadline:.now()+2.5,execute:close)
    }
}
