import Cocoa
// Source for Mây's native icon family. Coordinates use a 1024 pt, top-left artboard.
func icon(_ size:Int) throws -> Data {
    let space=CGColorSpace(name:CGColorSpace.sRGB)!
    let c=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x:0,y:CGFloat(size));c.scaleBy(x:CGFloat(size)/1024,y:-CGFloat(size)/1024)
    func col(_ n:Int,_ a:CGFloat=1)->CGColor {
        CGColor(colorSpace:space,components:[CGFloat(n>>16)/255,CGFloat(n>>8&255)/255,CGFloat(n&255)/255,a])!
    }
    func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x,y:y)}
    func gradient(_ colors:[CGColor],_ a:CGPoint,_ b:CGPoint){
        c.drawLinearGradient(CGGradient(colorsSpace:space,colors:colors as CFArray,locations:nil)!,start:a,end:b,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func light(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ n:Int,_ a:CGFloat){
        c.drawRadialGradient(CGGradient(colorsSpace:space,colors:[col(n,a),col(n,0)] as CFArray,locations:nil)!,startCenter:p(x,y),startRadius:0,endCenter:p(x,y),endRadius:r,options:[])
    }
    func capsule(_ rect:CGRect,_ r:CGFloat)->CGPath {CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil)}
    let tile=capsule(CGRect(x:96,y:96,width:832,height:832),188)
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-CGFloat(size)*0.014),blur:CGFloat(size)*0.025,color:col(0x071436,0.32))
    c.addPath(tile);c.setFillColor(col(0x101b45));c.fillPath();c.restoreGState()
    c.saveGState();c.addPath(tile);c.clip()
    gradient([col(0x111039),col(0x162467),col(0x076a92)],p(480,120),p(680,930))
    light(125,395,545,0x9d66ff,0.82);light(870,148,465,0x326cff,0.84);light(780,890,420,0x06f4d7,0.75)
    for j in 0..<3 {
        let z=CGFloat(j)*72,arc=CGMutablePath()
        arc.move(to:p(60,624+z));arc.addCurve(to:p(985,348+z),control1:p(405,929+z),control2:p(724,806-z))
        arc.addLine(to:p(992,1000));arc.addLine(to:p(50,1000));arc.closeSubpath()
        c.saveGState();c.addPath(arc);c.clip()
        gradient([col(0x91fffb,0.28),col(0x143b89,0.19),col(0x0795ae,0.45)],p(460,630+z),p(520,935+z));c.restoreGState()
        c.addPath(arc);c.setStrokeColor(col(0xe9ffff,0.18));c.setLineWidth(2.2);c.strokePath()
    }
    c.addPath(tile);c.setLineWidth(11);c.setStrokeColor(col(0xcfedff,0.32));c.strokePath()
    let cloud=CGMutablePath()
    cloud.move(to:p(359,713));cloud.addCurve(to:p(329,437),control1:p(187,713),control2:p(164,476))
    cloud.addCurve(to:p(684,406),control1:p(356,248),control2:p(611,224))
    cloud.addCurve(to:p(671,713),control1:p(865,427),control2:p(870,713))
    cloud.closeSubpath()
    c.saveGState();c.setShadow(offset:CGSize(width:0,height:-CGFloat(size)*0.021),blur:CGFloat(size)*0.038,color:col(0x06154d,0.68))
    c.addPath(cloud);c.setFillColor(col(0xdcedff));c.fillPath();c.restoreGState()
    c.saveGState();c.addPath(cloud);c.clip()
    gradient([col(0xffffff),col(0xeffbff),col(0x8feeff)],p(480,366),p(565,729))
    light(290,683,240,0xb099ff,0.68)
    c.addPath(cloud);c.setStrokeColor(col(0xffffff,0.74));c.setLineWidth(12);c.strokePath()
    let bars:[CGFloat]=size<=32 ? [104,230,142] : [90,163,243,166,90]
    for (i,h) in bars.enumerated(){
        let x=512+(CGFloat(i)-CGFloat(bars.count-1)/2)*(size<=32 ? 103:79),r:CGFloat=size<=32 ? 33:24
        let path=capsule(CGRect(x:x-r,y:538-h/2,width:2*r,height:h),r)
        c.saveGState();c.addPath(path);c.clip()
        gradient([col(0x141144),col(0x2650a6)],p(x,438),p(x,664));c.restoreGState()
    }
    c.restoreGState()
    func star(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat){
        let s=CGMutablePath();s.move(to:p(x,y-radius))
        for (dx,dy) in [(1.0,0.0),(0.0,1.0),(-1.0,0.0),(0.0,-1.0)] {s.addQuadCurve(to:p(x+radius*dx,y+radius*dy),control:p(x,y))}
        c.addPath(s);c.setFillColor(col(0xe2ffff));c.fillPath()
    }
    star(733,281,64)
    if size>32 {star(807,217,22);star(269,350,28)}
    c.restoreGState()
    return NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
}
let dir=URL(fileURLWithPath:CommandLine.arguments[1])
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
for n in [16,32,128,256,512] {
    for scale in 1...2 {
        let name="icon_\(n)x\(n)"+(scale==2 ? "@2x":"")+".png"
        try icon(n*scale).write(to:dir.appendingPathComponent(name))
    }
}
