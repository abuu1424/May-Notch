import Cocoa

struct MotionPrefs:Codable {
    var speed=100.0, bounce=36.0, density=52.0, hue=175.0
    var autoLight=true, accent=false, reverse=false, curtain=true, dawn=true
    var scenery=true,pet=true,waves=true,events=true,slide=true,copy=true
    static func read(_ key:String="motion8")->Self {
        if let data=prefs.data(forKey:key),let p=try? JSONDecoder().decode(Self.self,from:data){return p}
        return Self()
    }
    func save(_ key:String="motion8"){if let data=try? JSONEncoder().encode(self){prefs.set(data,forKey:key)}}
    static func sky(_ hour:Int)->Int {
        switch hour {case 5..<11:return 0;case 11..<15:return 1;case 15..<18:return 2;case 18..<23:return 3;default:return 4}
    }
}
final class Motion8:NSObject {
    var opt=MotionPrefs.read()
    let sheet=CALayer(),primary=CATextLayer(),remaining=CATextLayer()
    var tab=0
    private var expressions=[Int:CGImage]()
    func pose(_ v:Island,_ index:Int)->Any? {
        if index==0{return expressions[0] ?? v.cat.contents}
        if expressions[index]==nil {expressions[index]=v.glassUI.kitten(index)}
        return expressions[index]
    }
    let rail=CAGradientLayer(),folds=CALayer(),sun=CALayer(),mascot=CALayer(),rays=CAShapeLayer()
    var light:Bool?,phase = -1, lastPet=0.0,petStep=0, lastLevel=0.0
    var lastCopy=NSPasteboard.general.changeCount
    weak var host:Island?
    var panel:NSPanel?
    var garden=CALayer(),celebrateUntil=Date.distantPast
    var dt:Double {100/max(50,min(180,opt.speed))}
    var highlight:NSColor {NSColor(hue:opt.hue/360,saturation:0.56,brightness:1,alpha:1)}
    func build(_ v:Island){
        host=v;light=nil
        expressions[0]=v.glassUI.kitten()
        rail.sublayers=nil;folds.sublayers=nil
        v.box(v.hud,rail,37,(v.top-15)/2,101,15,.black,7.5)
        rail.masksToBounds=true
        folds.anchorPoint=CGPoint(x:1,y:0.5)
        v.box(rail,folds,0,0,101,15)
        for i in 0..<9 {
            let pleat=CAGradientLayer()
            let w=101.0/9
            v.box(folds,pleat,Double(i)*w,0,w+0.5,15)
            pleat.startPoint=CGPoint(x:0,y:0);pleat.endPoint=CGPoint(x:1,y:0.05)
            pleat.colors=[0.14,0.38,0.81,0.50,0.14].map{NSColor(hue:0.607,saturation:0.35,brightness:$0,alpha:1).cgColor}
            pleat.locations=[0,0.29,0.48,0.65,1]
        }
        v.box(rail,sun,44,2,12,12,NSColor(calibratedRed:1,green:0.96,blue:0.75,alpha:1),6)
        sun.shadowColor=NSColor.yellow.cgColor;sun.shadowRadius=5;sun.shadowOpacity=1;sun.shadowOffset = .zero
        let path=CGMutablePath()
        for i in 0..<12 {
            let a=Double(i)*Double.pi/6
            path.move(to:CGPoint(x:6+8*cos(a),y:6+8*sin(a)))
            path.addLine(to:CGPoint(x:6+13*cos(a),y:6+13*sin(a)))
        }
        rays.frame=sun.bounds;rays.path=path;rays.strokeColor=NSColor.white.withAlphaComponent(0.85).cgColor;rays.lineWidth=1
        sun.addSublayer(rays)
        v.box(v.hud,mascot,181,(v.top-26)/2,26,26)
        mascot.contents=expressions[0];mascot.contentsGravity = .resizeAspect
    }
    func show(_ v:Island,_ value:Float,_ day:Bool,_ fresh:Bool){
        let f=CGFloat(max(0,min(1,value)))
        let smooth = !v.reduced && (day ? opt.dawn:opt.curtain)
        let change=light != day
        light=day
        let target=day ? sun:folds,key=day ? "position.y":"transform.scale.x"
        let dest=day ? 18-f*11:max(0.001,1-f)
        let start=(target.presentation()?.value(forKeyPath:key) as? NSNumber)?.doubleValue ?? dest
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        v.level.isHidden=day ? opt.dawn:opt.curtain
        rail.isHidden = !v.level.isHidden
        sun.isHidden = !day;folds.isHidden=day
        mascot.contents=pose(v,day && f>0.63 ? 1:0)
        mascot.isHidden = !enabled("cat") || !opt.pet || v.gaming
        let color=opt.accent ? highlight:v.albumTint
        rail.colors = day ? [NSColor(hue:0.64-0.08*f,saturation:0.73,brightness:0.22+0.68*f,alpha:1).cgColor,NSColor(hue:0.02+0.11*f,saturation:0.67,brightness:0.4+0.6*f,alpha:1).cgColor] : [color.cgColor,color.blended(withFraction:0.55,of:.white)!.cgColor]
        rays.strokeEnd=0.4+0.6*f
        target.setValue(dest,forKeyPath:key)
        target.removeAnimation(forKey:"travel")
        guard smooth else{return}
        let spring=CASpringAnimation(keyPath:key)
        spring.fromValue=change || fresh ? (day ? 18.0:1.0):start
        spring.toValue=dest;spring.mass=1;spring.stiffness=330
        spring.damping=36-min(18,max(0,opt.bounce)*0.25)
        spring.duration=min(0.68,spring.settlingDuration);spring.speed=Float(1/dt)
        target.add(spring,forKey:"travel")
        if f==0 && !day {pulse(v.speaker,"transform.scale",[1,0.55,1.08,1],0.32)}
        if !mascot.isHidden {pulse(mascot,day ? "transform.scale.y":"transform.translation.x",day ? [1,0.75,1]:[0,-5,1,0],0.4)}
    }
    func pulse(_ layer:CALayer,_ key:String,_ values:[Double],_ duration:Double,_ loop:Bool=false){
        let a=CAKeyframeAnimation(keyPath:key)
        a.values=values;a.duration=duration*dt;a.calculationMode = .cubic
        if loop {a.repeatCount = .infinity;a.preferredFrameRateRange=CAFrameRateRange(minimum:12,maximum:24,preferred:24)}
        layer.add(a,forKey:"m8."+key)
    }
    func sound(_ v:Island,_ power:Double){
        guard opt.waves,!v.reduced,v.song.playing,power.isFinite else{return}
        lastLevel=CACurrentMediaTime()
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        for (i,b) in (v.expanded ? v.bars:v.tiny).enumerated(){
            let start=b.presentation()?.transform.m22 ?? b.transform.m22
            b.removeAnimation(forKey:"wave")
            let h=0.16+min(1,max(0,power))*(0.72+0.22*sin(Double(i)*2+lastLevel*5))
            b.transform=CATransform3DMakeScale(1,h,1)
            pulse(b,"transform.scale.y",[start,h+(h-start)*0.14,h],0.14)
        }
    }
    func wing(_ v:Island,_ wing:CALayer,_ side:Int,_ moving:Bool) {
        let icons=[0:"waveform.path",6:"fish.fill",8:"cloud.rain.fill",9:"leaf.fill"]
        guard let symbol=icons[v.sceneStyle] else{return}
        let item=CALayer(),w=wing.bounds.width
        v.box(wing,item,1,3,max(6,w-2),max(5,wing.bounds.height-6))
        v.icon(item,symbol);item.opacity=0.8
        let tint=CALayer();v.box(wing,tint,0,0,w,wing.bounds.height,(opt.accent ? highlight:v.albumTint).withAlphaComponent(0.26),5)
        if moving {pulse(item,"transform.translation.y",side==0 ? [2,-2,2]:[-2,2,-2],4,true);pulse(item,"transform.translation.x",[-3,3,-3],5,true)}
    }
}

extension Motion8 {
    // One static drawing per open scene. Only the small foreground layers move.
    func scene(_ v:Island,_ speed:Double){
        guard [0,1,6,8,9].contains(v.sceneStyle),opt.scenery else{return}
        let style=v.sceneStyle, host=v.surface, w=400.0,h=360.0
        let phase=opt.autoLight ? MotionPrefs.sky(Calendar.current.component(.hour,from:Date())):3
        self.phase=phase
        let sky:[NSColor]=[.systemOrange,.systemCyan,.systemPink,.systemIndigo,.systemBlue]
        let t=sky[phase],accent=opt.accent ? highlight:v.albumTint
        let card=CALayer()
        v.box(host,card,0,v.top,w,h)
        let count=Int(min(100,max(0,opt.density)))
        let image=NSImage(size:NSSize(width:w,height:h),flipped:true){rect in
            func dot(_ x:Double,_ y:Double,_ r:Double,_ color:NSColor){
                color.setFill();NSBezierPath(ovalIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
            }
            func poly(_ points:[CGPoint],_ color:NSColor){
                let p=NSBezierPath();p.move(to:points[0]);points.dropFirst().forEach{p.line(to:$0)}
                p.close();color.setFill();p.fill()
            }
            let base:[NSColor]=[.systemTeal,.systemPurple,.systemCyan,.systemBlue,.systemBlue,.systemPink,.systemTeal,.systemPink,.systemIndigo,.systemGreen]
            let alpha:CGFloat=[0.44,0.5,0.54,0.39,0.26][phase]
            NSGradient(colors:[t.withAlphaComponent(alpha),base[style].withAlphaComponent(0.28),NSColor.black.withAlphaComponent(0.38)])?.draw(in:rect,angle:90)
            if style==1 {
                let circle=NSBezierPath(ovalIn:CGRect(x:307,y:12,width:75,height:75))
                NSGradient(starting:t,ending:.black)?.draw(in:circle,angle:45)
                let halo=NSBezierPath(ovalIn:CGRect(x:289,y:41,width:111,height:19))
                var tr=AffineTransform();tr.translate(x:345,y:50);tr.rotate(byDegrees:-22);tr.translate(x:-345,y:-50)
                halo.transform(using:tr);NSColor.white.withAlphaComponent(0.56).setStroke();halo.stroke()
            } else if style==6 {
                for i in 0..<14 {
                    let x=Double(i*34)
                    poly([CGPoint(x:x,y:0),CGPoint(x:x+12,y:0),CGPoint(x:x-80,y:h*0.74),CGPoint(x:x-119,y:h*0.74)],NSColor.cyan.withAlphaComponent(0.043))
                }
                for i in 0..<38 {
                    let x=Double(i*129%403),y=h-Double(i*47%66)
                    if x>35 && x<365 {continue}
                    let p=NSBezierPath();p.move(to:CGPoint(x:x,y:h));p.curve(to:CGPoint(x:x+5,y:y),controlPoint1:CGPoint(x:x-13,y:h-5),controlPoint2:CGPoint(x:x+16,y:y+12))
                    NSColor.systemTeal.withAlphaComponent(0.42).setStroke();p.lineWidth=2;p.stroke()
                    dot(x+5,y,1.8,i%3==0 ? .systemOrange:.cyan)
                }
            } else if style==8 {
                for i in 0..<22 {
                    let x=Double(i*19),y=h*(0.31+Double((i*53)%41)/100)
                    NSColor(white:0.04,alpha:0.67).setFill();NSRect(x:x,y:y,width:18,height:h-y).fill()
                    for j in 0..<23 where y+Double(j*8)<h-4 {
                        (j%4==0 ? NSColor.systemOrange:NSColor.systemCyan).withAlphaComponent(0.59).setFill()
                        NSRect(x:x+Double((i+j)%3)*5+1,y:y+Double(j*8),width:3,height:4).fill()
                    }
                }
            } else {
                dot(344,h*0.26,19,NSColor.white.withAlphaComponent(0.63))
                for i in 0..<8 {
                    let x=Double(i*61),y=h*(0.36+Double(i*17%24)/100)
                    if style==0 {
                        poly([CGPoint(x:x-79,y:h),CGPoint(x:x,y:y),CGPoint(x:x+118,y:h)],NSColor(white:0.07,alpha:0.57))
                        poly([CGPoint(x:x-12,y:y+(h-y)*0.16),CGPoint(x:x,y:y),CGPoint(x:x+20,y:y+(h-y)*0.17),CGPoint(x:x,y:y+11)],NSColor.white.withAlphaComponent(0.55))
                    } else {
                        NSColor(hue:0.36,saturation:0.7,brightness:0.40,alpha:0.51).setFill()
                        NSBezierPath(ovalIn:CGRect(x:x-142,y:y,width:312,height:h*1.6)).fill()
                    }
                }
            }
            for i in 0..<count {
                let x=Double(i*179%397),y=Double(i*71%max(1,Int(h)))
                dot(x,style==9 ? h*0.7+y*0.3:y,i%6==0 ? 1.65:0.7,(style==9 ? NSColor.yellow:.white).withAlphaComponent(0.5))
            }
            return true
        }
        card.contents=image.cgImage(forProposedRect:nil,context:nil,hints:nil)
        let moving=speed>0 && !v.reduced
        if moving {
            for i in 0..<(style==8 ? 10:4) {
                let layer=CALayer(),x=CGFloat(i*131%397),y=h*Double(i*37%95+3)/100
                if style==8 {
                    v.box(card,layer,x,y,1,21,NSColor.white.withAlphaComponent(0.38))
                    layer.setAffineTransform(CGAffineTransform(rotationAngle:0.19))
                    pulse(layer,"transform.translation.y",[-y-28,h-y+28],(1.35+Double(i%4)*0.2)/speed,true)
                } else {
                    v.box(card,layer,x,y,20,14);v.icon(layer,[0:"wind",1:"sparkle",6:"fish.fill",9:"cloud.fill"][style]!)
                    layer.opacity=0.38
                    pulse(layer,"transform.translation.x",[-25,34,-25],(11+Double(i))/speed,true)
                    pulse(layer,"transform.translation.y",[0,-6,0],(4+Double(i))/speed,true)
                }
            }
        }
        let wash=CAGradientLayer();wash.frame=card.bounds;wash.startPoint=CGPoint(x:0,y:0);wash.endPoint=CGPoint(x:1,y:1)
        wash.colors=[accent.withAlphaComponent(0.18).cgColor,NSColor.black.withAlphaComponent(0.32).cgColor,accent.withAlphaComponent(0.07).cgColor];card.addSublayer(wash)
    }
    func grow(_ v:Island){
        guard v.expanded,!v.quick,!v.verseOpen,let end=v.deadline ?? (celebrateUntil>Date() ? Date():nil) else{garden.isHidden=true;return}
        if garden.superlayer==nil {
            v.box(v.body,garden,170,249,65,26)
            for i in 0..<5 {
                let stem=CALayer();v.box(garden,stem,CGFloat(i)*12,0,1.5,20,v.mint,1)
                let flower=CALayer();v.box(stem,flower,-4,-4,10,10);v.icon(flower,"camera.macro")
            }
        }
        garden.isHidden=false
        let f=max(0,min(1,1-end.timeIntervalSinceNow/1500))
        if tab==1,let sky=sheet.sublayers?.first as? CAGradientLayer {
            let tone=NSColor(hue:0.5-f*0.42,saturation:0.79,brightness:0.92,alpha:0.38)
            sky.colors=[tone.cgColor,NSColor.black.withAlphaComponent(0.08).cgColor]
        }
        for (i,s) in (garden.sublayers ?? []).enumerated(){
            let height=2+f*Double([14,20,15,19,12][i])
            s.frame=CGRect(x:CGFloat(i)*12,y:24-height,width:1.5,height:height)
            s.sublayers?.first?.opacity=Float(max(0,min(1,6*f-Double(i))))
        }
    }
    func react(_ v:Island,_ kind:Int){
        guard !v.reduced,enabled("cat"),opt.pet else{return}
        if tab==1,let pet=sheet.sublayers?.first(where:{$0.name=="studyPet"}) {
            pet.contents=pose(v,kind==4 ? 4:kind==0 ? 1:0)
            if kind==4 {pulse(pet,"transform.translation.y",[0,-16,0,-12,0],1.1)}
        }
        v.cat.contents=pose(v,kind==0 ? 2:kind==4 ? 4:v.sceneStyle==8 ? 3:0)
        if kind==0 {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.85){[weak v] in
                if let v {v.cat.contents=self.pose(v,v.night ? 1:0)}
            }
        }
        if kind==2 || (kind==5 && v.sceneStyle==1) {
            let fly=CATextLayer();v.text(v.footer,fly,22,152,22,12,.white,kind==2 ? "🦋":"✦",true)
            pulse(fly,"transform.translation.x",[0,18,36,17,0],2.3)
            pulse(fly,"transform.translation.y",[0,4,-6,1,0],2.3)
            DispatchQueue.main.asyncAfter(deadline:.now()+2.8){fly.removeFromSuperlayer()}
        }
        switch kind%7 {
        case 0:pulse(v.cat,"transform.scale.y",[1,0.68,0.67,1],2.5)
        case 1:pulse(v.cat,"transform.scale.x",[1,1.14,0.96,1],1.1)
        case 2:pulse(v.cat,"transform.translation.x",[0,-14,6,-2,0],1.3)
        case 3:pulse(v.cat,"transform.rotation.z",[0,-0.34,0.24,0],0.9)
        case 4:pulse(v.cat,"transform.translation.y",[0,-9,0,-6,0],0.94)
        case 5:pulse(v.cat,"transform.rotation.z",[0,0.18,-0.18,0.18,0],1.6)
        default:pulse(v.cat,"transform.scale",[1,0.89,1.11,1],1.5)
        }
    }
    func periodic(_ v:Island){
        grow(v)
        guard !v.reduced,!v.quick,!v.verseOpen,CACurrentMediaTime()-lastPet>12 else{return}
        lastPet=CACurrentMediaTime();petStep+=1
        react(v,v.night ? 0:v.deadline != nil ? 1:petStep%7)
    }
    func event(_ v:Island,_ layer:CALayer?,_ symbol:String){
        guard let layer,opt.events,!v.reduced else{return}
        pulse(layer,"transform.scale",[0.75,1.045,1],0.38)
        let glyph=CALayer();v.box(layer,glyph,6,7,22,22);v.icon(glyph,symbol)
        pulse(glyph,"transform.translation.y",symbol=="doc.on.doc.fill" ? [-22,1,0]:[-5,3,-2,0],0.45)
        if symbol=="bolt.fill"{pulse(glyph,"opacity",[0.15,1,0.25,1],0.85)}
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5){glyph.removeFromSuperlayer()}
    }
}

extension Motion8 {
    static let switches:[(String,WritableKeyPath<MotionPrefs,Bool>)]=[
        ("Rèm âm lượng",\.curtain),("Bình minh",\.dawn),("Cảnh nhiều lớp",\.scenery),("Theo giờ địa phương",\.autoLight),
        ("Mướp tương tác",\.pet),("Sóng âm thật",\.waves),("Sự kiện thiết bị",\.events),("Chuyển bìa",\.slide),
        ("Đảo hướng bìa",\.reverse),("Màu nhấn riêng",\.accent),("Báo khi sao chép",\.copy)]
    static let sliders:[(String,WritableKeyPath<MotionPrefs,Double>,Double,Double)]=[
        ("Tốc độ (%)",\.speed,55,160),("Độ nảy rèm",\.bounce,0,65),("Mật độ hạt",\.density,0,100),("Sắc độ (°)",\.hue,0,360)]
    @objc func open(){
        guard let v=host else{return}
        NSApp.activate(ignoringOtherApps:true)
        if let panel {panel.makeKeyAndOrderFront(nil);return}
        let win=NSPanel(contentRect:CGRect(x:0,y:0,width:434,height:478),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        win.title="Mây 8 · Chuyển động";win.isReleasedWhenClosed=false;win.hidesOnDeactivate=false
        let bg=NSVisualEffectView(frame:win.contentView!.bounds);bg.material = .underWindowBackground;win.contentView=bg
        for (i,row) in Self.switches.enumerated(){
            let b=NSButton(checkboxWithTitle:row.0,target:self,action:#selector(adjust(_:)))
            b.tag=i;b.state=opt[keyPath:row.1] ? .on:.off
            b.frame=NSRect(x:20+i%2*204,y:432-i/2*30,width:200,height:26);bg.addSubview(b)
        }
        for (i,row) in Self.sliders.enumerated(){
            let label=NSTextField(labelWithString:row.0)
            label.frame=NSRect(x:22,y:239-i*34,width:116,height:23);bg.addSubview(label)
            let s=NSSlider(value:opt[keyPath:row.1],minValue:row.2,maxValue:row.3,target:self,action:#selector(adjust(_:)))
            s.isContinuous=false;s.frame=NSRect(x:145,y:239-i*34,width:209,height:23);s.tag=i;s.setAccessibilityLabel(row.0);bg.addSubview(s)
            let value=NSTextField(labelWithString:String(s.integerValue));value.tag=80+i
            value.frame=NSRect(x:366,y:239-i*34,width:52,height:22);bg.addSubview(value)
        }
        let note=NSTextField(wrappingLabelWithString:"Sóng dùng âm thanh ứng dụng khi bật dò giọng. Khi sao chép, Mây chỉ kiểm tra trạng thái và loại dữ liệu. Lưu cùng bộ giao diện trong Cài đặt.")
        note.font = .systemFont(ofSize:12);note.frame=CGRect(x:22,y:60,width:388,height:64);bg.addSubview(note)
        for (i,label) in ["Thử rèm","Thử nắng","Thử Mướp"].enumerated(){
            let b=NSButton(title:label,target:self,action:#selector(demo(_:)))
            b.tag=i;b.frame=NSRect(x:18+i*133,y:19,width:128,height:31);bg.addSubview(b)
        }
        panel=win;win.center();win.makeKeyAndOrderFront(nil);v.pending?.cancel()
    }
    @objc func demo(_ sender:NSButton){
        guard let v=host else{return}
        if sender.tag==2 {v.quick=false;v.setOpen(true);page(v,0);v.refresh();v.reshape(true);petStep+=1;react(v,petStep%7)}
        else {v.volumeHUD(0.72,light:sender.tag==1)}
    }
    @objc func adjust(_ sender:NSControl){
        if let b=sender as? NSButton {opt[keyPath:Self.switches[b.tag].1]=b.state == .on}
        if let s=sender as? NSSlider {
            opt[keyPath:Self.sliders[s.tag].1]=s.doubleValue.rounded()
            (s.superview?.viewWithTag(80+s.tag) as? NSTextField)?.stringValue=String(s.integerValue)
        }
        apply()
    }
    func apply(){
        opt.save()
        guard let v=host else{return}
        v.skyState="";v.startScene(v.expanded);v.animate();v.updateVoice();v.sideLyric()
    }
    func paste(_ v:Island){
        guard opt.copy,enabled("pins"),!v.sideSleeping,!v.gaming else{return}
        let pb=NSPasteboard.general,n=pb.changeCount
        guard n != lastCopy else{return}
        lastCopy=n
        guard opt.events,!v.reduced,!(pb.types ?? []).contains(where:{$0.rawValue.contains("Concealed") || $0.rawValue.contains("Transient")}) else{return}
        if v.expanded {event(v,v.glassUI.dock,"doc.on.doc.fill")}
        else if !v.hudVisible && v.phoneIcon.opacity==0 {v.notify("Đã sao chép")}
    }
}

extension Motion8 {
    func page(_ v:Island,_ index:Int){
        let prev=tab;tab=index
        if garden.superlayer===sheet {garden.removeFromSuperlayer();garden.sublayers=nil}
        v.showControls(index==0 && v.expanded)
        if index==0 {sheet.removeFromSuperlayer();sheet.sublayers=nil}
        let mark=v.glassUI.dock.sublayers?.first(where:{$0.name=="selected8"})
        mark?.position.x=37+CGFloat(index*67)
        if !v.reduced,let mark,prev != index {pulse(mark,"transform.translation.x",[Double(prev-index)*67,0],0.29)}
        guard index>0,let app=NSApp.delegate as? App else{return}
        sheet.sublayers=nil
        v.box(v.body,sheet,26,0,348,296,NSColor(white:0.045,alpha:1),26)
        sheet.zPosition=5;sheet.masksToBounds=true
        let glow=CAGradientLayer();glow.frame=sheet.bounds
        glow.colors=[v.albumTint.withAlphaComponent(0.26).cgColor,NSColor.black.withAlphaComponent(0.08).cgColor]
        sheet.addSublayer(glow);sheet.borderWidth=0.7;sheet.borderColor=NSColor.white.withAlphaComponent(0.17).cgColor
        v.text(sheet,CATextLayer(),19,15,308,20,.white,["","Học tập","Khay tạm","Lịch và bài tập","Cài đặt"][index])
        var rows=[String]()
        switch index {
        case 1:rows=["","Mục tiêu và phiên học  ›"]
        case 2:rows=["Mở khay kéo thả  ›","Ghim và sao chép  ›"]
        case 3:rows=["Quản lý lịch và bài tập  ›","Thêm bài tập  ＋"]
        default:rows=["Hiệu ứng và xem thử  ›","Giao diện, lời và bộ đã lưu  ›"]
        }
        for (i,name) in rows.enumerated(){
            let row=CALayer()
            v.box(sheet,row,16,185+CGFloat(i*50),316,43,NSColor.white.withAlphaComponent(0.09),15)
            v.glint(row)
            v.text(row,i==0 ? primary:CATextLayer(),16,11,286,14,.white,name)
        }
        if index==1 {
            v.text(sheet,remaining,18,57,204,39,.white,"")
            let pet=CALayer();v.box(sheet,pet,230,48,82,82);pet.contents=pose(v,v.night ? 1:0);pet.name="studyPet";pet.isHidden = !enabled("cat")
            if !v.reduced && opt.pet {pulse(pet,"transform.translation.y",[0,-4,0],2,true)}
            v.text(sheet,CATextLayer(),20,117,192,13,v.gray,"Hôm nay · "+String(completed())+" phiên")
            updateStudy(v)
        } else {
            let items:[String]
            if index==3 {
                items=app.agenda.tasks.sorted{$0.due<$1.due}.map{$0.label}+app.agenda.upcoming.map{($0.title ?? "Sự kiện")+" · "+DateFormatter.localizedString(from:$0.startDate,dateStyle:.short,timeStyle:.short)}
            } else if index==2 {items=v.links.map{$0.lastPathComponent}}
            else {items=["Mây 8.0  ·  Liquid Glass","Tốc độ   "+String(Int(opt.speed))+"%","Hiệu ứng theo mức pin và tải máy"]}
            for (i,title) in (items.isEmpty ? [index==3 ? "Chưa có lịch sắp tới":"Kéo tệp vào notch để giữ tạm"]:items).prefix(3).enumerated(){
                v.text(sheet,CATextLayer(),21,60+CGFloat(i*37),306,14,v.gray,title)
            }
        }
        if !v.reduced {pulse(sheet,"transform.translation.x",[prev<index ? 42:-42,0],0.3);pulse(sheet,"opacity",[0.1,1],0.25)}
    }
    func updateStudy(_ v:Island){
        guard tab==1 else{return}
        let s=max(0,Int(ceil(v.deadline?.timeIntervalSinceNow ?? 1500)))
        remaining.string=String(format:"%02d:%02d",s/60,s%60)
        primary.string=enabled("study") ? (v.deadline==nil ? "Bắt đầu phiên 25 phút":"Dừng phiên học"):"Đã tắt phiên học"
        if garden.isHidden && v.deadline==nil && celebrateUntil<Date(),let gradient=sheet.sublayers?.first as? CAGradientLayer {
            gradient.colors=[v.albumTint.withAlphaComponent(0.26).cgColor,NSColor.black.withAlphaComponent(0.08).cgColor]
        }
        if !garden.isHidden && garden.superlayer !== sheet {garden.removeFromSuperlayer();sheet.addSublayer(garden);garden.frame.origin=CGPoint(x:221,y:144)}
    }
    func tap(_ v:Island,_ p:CGPoint){
        guard tab>0,let app=NSApp.delegate as? App else{return}
        let y=p.y-v.top
        guard y>=185,y<278,p.x>=42,p.x<358 else{return}
        let first=y<231
        switch tab {
        case 1:
            if first {if enabled("study"){v.toggleFocus();updateStudy(v)}}else{v.glassUI.menu(v,p,1)}
        case 2:
            if first {if enabled("shelf"){v.showShelf()}}
            else if enabled("pins"){app.pinMenu.popUp(positioning:nil,at:p,in:v)}
        case 3:
            if first {v.glassUI.menu(v,p,3)}else{app.editTask(NSMenuItem())}
        default:if first {open()}else{app.showPreferences()}
        }
    }
}
