import AppKit

typealias C = CGFloat
func ink(_ hex:Int,_ alpha:C=1)->NSColor {
    NSColor(srgbRed:C(hex>>16)/255,green:C(hex>>8&255)/255,blue:C(hex&255)/255,alpha:alpha)
}
let amber=ink(0xffbb58), white=ink(0xfff9f2), muted=ink(0xbcbcc6)
func box(_ x:C,_ y:C,_ w:C,_ h:C,_ r:C,_ color:NSColor) {
    color.setFill()
    NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()
}
func dot(_ x:C,_ y:C,_ r:C,_ color:NSColor) {
    color.setFill()
    NSBezierPath(ovalIn:NSRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
}
func text(_ s:String,_ x:C,_ y:C,_ size:C,_ color:NSColor,_ weight:NSFont.Weight = .regular) {
    (s as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color])
}
func save(_ w:Int,_ h:Int,_ file:String,_ draw:()->Void) {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx=NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=ctx
    ctx.cgContext.translateBy(x:0,y:C(h))
    ctx.cgContext.scaleBy(x:1,y:-1)
    NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx.cgContext,flipped:true)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
}
func bird(_ x:C,_ y:C,_ width:C) {
    let ctx=NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    ctx.translateBy(x:x,y:y)
    ctx.scaleBy(x:width/100,y:width/100)
    box(0,0,100,100,23,ink(0x171719))
    let body=NSBezierPath()
    body.move(to:NSPoint(x:19,y:37))
    body.curve(to:NSPoint(x:21,y:35),controlPoint1:NSPoint(x:17,y:34),controlPoint2:NSPoint(x:19,y:34))
    body.line(to:NSPoint(x:42,y:47))
    body.curve(to:NSPoint(x:47,y:47),controlPoint1:NSPoint(x:44,y:48.2),controlPoint2:NSPoint(x:45,y:48.2))
    body.line(to:NSPoint(x:63,y:34))
    body.line(to:NSPoint(x:74,y:42))
    body.line(to:NSPoint(x:67,y:57))
    body.curve(to:NSPoint(x:34,y:60),controlPoint1:NSPoint(x:60,y:72),controlPoint2:NSPoint(x:44,y:73))
    body.close()
    white.setFill()
    body.fill()
    dot(68,34,11,amber)
    box(18,72,64,4,2,white)
    ctx.restoreGState()
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=size*scale
        let suffix=scale==2 ? "@2x" : ""
        save(n,n,"build/Perch.iconset/icon_\(size)x\(size)\(suffix).png"){bird(C(n)*0.085,C(n)*0.085,C(n)*0.83)}
    }
}
save(256,256,"assets/icon.png"){ bird(0,0,256) }
if !CommandLine.arguments.contains("--motion") { exit(0) }

func tween(_ time:C,_ start:C,_ duration:C)->C{
    let t=min(1,max(0,(time-start)/duration))
    return t*t*(3-2*t)
}
func drawFrame(_ t:C) {
    let ctx=NSGraphicsContext.current!.cgContext
    let rise=tween(t,1.65,0.44)-tween(t,4.95,0.38)
    let jump=tween(t,4.94,0.42)-tween(t,8.35,0.55)
    let press=tween(t,4.48,0.12)-tween(t,4.87,0.14)
    let wait=tween(t,0.44,0.22)-tween(t,5.75,0.3)
    let approach=tween(t,0.85,0.78)-tween(t,5.15,0.7)
    let gradient=NSGradient(colors:[ink(0x636da1),ink(0xadb3ce),ink(0xf6ccb0)])!
    gradient.draw(in:NSRect(x:0,y:0,width:960,height:500),angle:82)
    for (i,c) in [0x878eae,0x596687,0x324265,0x1a2946].enumerated() {
        let k=C(i)
        let path=NSBezierPath()
        path.move(to:.init(x:0,y:500))
        path.line(to:.init(x:0,y:228+k*42))
        path.curve(to:.init(x:960,y:245+k*32),controlPoint1:.init(x:310,y:420+k*33),controlPoint2:.init(x:620,y:102+k*77))
        path.line(to:.init(x:960,y:500))
        path.close()
        ink(c).setFill();path.fill()
    }
    bird(23,21,39)
    text("Perch",72,26,23,white,.semibold)
    text("SIMULATION",831,30,13,white,.semibold)
    func editor(_ name:String,_ file:String,_ x:C,_ y:C,_ color:NSColor) {
        ctx.saveGState();ctx.translateBy(x:x,y:y)
        box(0,5,542,284,14,ink(0x040818,0.18))
        box(0,0,542,284,14,ink(0x191b22))
        box(0,0,542,38,14,ink(0x272933))
        box(0,20,542,18,0,ink(0x272933))
        for (i,c) in [0xfa706b,0xfac450,0x54c878].enumerated(){dot(18+C(i)*17,19,5,ink(c))}
        text(file+"  —  "+name,181,10,14,white,.medium)
        for i in 0..<7{box(17,61+C(i)*19,C(65-i%3*13),5,2,ink(0x484b58))}
        for i in 0..<6 {
            let y=63+C(i)*19
            let x=126+C(i%3)*17
            box(x,y,38,6,3,i%2==0 ? color:ink(0x9996db))
            box(x+46,y,C(43+i%3*38),6,3,ink(0x5c6275))
            box(x+99+C(i%3*38),y,46,6,3,ink(0x41485a))
        }
        box(14,195,514,1,0,ink(0x343745))
        text("TERMINAL",21,208,11,muted,.semibold)
        text(name=="Studio" ? "Preview ready. Render the full scene?   [y/n]" : "Running tests…",21,235,17,color,.medium)
        ctx.restoreGState()
    }
    editor("Studio","render.swift",281+170*(1-jump),88+38*(1-jump),amber)
    if jump<0.5 { editor("Atlas","tests.swift",78-210*jump,113,ink(0xa6c9ec)) }
    else { editor("Atlas","tests.swift",78-210*jump,113,ink(0xa6c9ec));editor("Studio","render.swift",281+170*(1-jump),88+38*(1-jump),amber) }
    box(0,0,960,500,0,ink(0x141627,0.36*rise))
    let w=180+314*rise,h=33+224*rise
    ctx.saveGState()
    let clip=NSBezierPath(roundedRect:NSRect(x:480-w/2,y:-30,width:w,height:h+30),xRadius:21,yRadius:21)
    ink(0x131417).setFill();clip.fill();clip.addClip()
    dot(480,15,5,ink(0x212433));dot(479,14,2,ink(0x3c465d))
    dot(480+w/2-19,16,4,amber.withAlphaComponent(wait*(1-rise)))
    if rise>0 {
        ctx.setAlpha(rise)
        box(243,82,474,67,12,ink(0x332b23))
        for (i,name) in ["Atlas","Studio","Folio","Beacon"].enumerated(){
            let y=C([57,116,174,221][i])
            let color=i==1 ? amber : ink(0xa2adf7)
            if i==1 {box(258,y-7,4,14,2,color);box(266,y-7,4,14,2,color)}
            else {dot(264,y,7,color);dot(264,y,5,ink(0x131417))}
            text(name,286,y-11,16,white,.medium)
            if i==1 {text("Approve the full render",382,y-21,16,white,.medium);text("The preview is ready.",382,y+2,14,muted)}
            else {text(["Running tests","","Checking layout","Turn finished"][i],382,y-10,15,muted)}
            let hot=i==1 && press>0.3
            box(672,y-13,26,26,6,hot ? amber:ink(0xffffff,0.09))
            text(String(i+1),680,y-10,15,hot ? ink(0x151515):white,.medium)
        }
    }
    ctx.restoreGState()
    let pointer=NSBezierPath()
    let x=688-171*approach, y=321-312*approach
    for (i,p) in [(0,0),(1,23),(7,17),(12,27),(16,25),(11,15),(19,15)].enumerated(){
        let point=NSPoint(x:x+C(p.0),y:y+C(p.1))
        if i==0{pointer.move(to:point)}else{pointer.line(to:point)}
    }
    pointer.close();ink(0x131313).setFill();pointer.fill();white.setStroke();pointer.lineWidth=1.5;pointer.stroke()
    let captions=["A quiet signal.","Find the window.","Press 2.","Back in Studio."]
    let index=t<1.6 ? 0:t<3.72 ? 1:t<5.2 ? 2:t<8.5 ? 3:0
    let fade=[1.6,3.72,5.2,8.5].map{abs(t-$0)}.min()!
    let a=min(1,fade*6)
    let title=captions[index]
    let width=(title as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:30,weight:.semibold)]).width
    text(title,480-width/2,416+6*(1-a),30,white.withAlphaComponent(a),.semibold)
    for i in 0..<4{box(434+C(i)*25,469,18,3,1.5,i==index ? amber:ink(0xffffff,0.28))}
}
for i in 0..<180 {
    autoreleasepool {save(960,500,String(format:"build/frames/%03d.png",i)){drawFrame(C(i)/20)}}
}
