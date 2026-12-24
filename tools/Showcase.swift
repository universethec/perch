
// Render a fictional desktop entirely offscreen. No screen captures or system events.
let W:C=1200, H:C=660
let fps=30, seconds=12
let zoom:C=1.6
var gc:CGContext { NSGraphicsContext.current!.cgContext }
func group(_ x:C=0,_ y:C=0,_ s:C=1,_ a:C=1,_ body:()->Void) {
    let c=gc
    c.saveGState()
    c.translateBy(x:x,y:y)
    c.scaleBy(x:s,y:s)
    if a<1 { c.setAlpha(a) }
    body()
    c.restoreGState()
}
func glow(_ x:C,_ y:C,_ w:C,_ h:C,_ col:NSColor,_ a:C) {
    group(x,y){
        gc.scaleBy(x:w,y:h)
        let colors=[1.0,0.82,0.42,0.09,0].map{ col.withAlphaComponent($0*a).cgColor }
        let g=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,colors:colors as CFArray,locations:[0,0.22,0.5,0.8,1])!
        gc.drawRadialGradient(g,startCenter:.zero,startRadius:0,endCenter:.zero,endRadius:1,options:[])
    }
}
func words(_ s:String,_ x:C,_ y:C,_ size:C,_ color:NSColor,_ weight:NSFont.Weight = .regular,_ center:Bool=false,_ mono:Bool=false) {
    let font=mono ? NSFont.monospacedSystemFont(ofSize:size,weight:weight):NSFont.systemFont(ofSize:size,weight:weight)
    let style:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:color,.kern:mono ? 0 : -size*0.018]
    let width=(s as NSString).size(withAttributes:style).width
    (s as NSString).draw(at:NSPoint(x:x-(center ? width/2:0),y:y),withAttributes:style)
}
func rim(_ x:C,_ y:C,_ w:C,_ h:C,_ r:C,_ c:NSColor,_ line:C=1) {
    let path=NSBezierPath(roundedRect:.init(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
    c.setStroke(); path.lineWidth=line;path.stroke()
}
func grad(_ r:CGRect,_ colors:[Int],_ angle:C=90) {
    NSGradient(colors:colors.map{ink($0)})!.draw(in:r,angle:angle)
}
func wall() {
    grad(.init(x:0,y:0,width:W,height:H),[0x202036,0x35384e,0x11121b,0x0a0a0d],58)
    glow(810,-95,830,480,ink(0xe4c6a9),0.72)
    glow(108,60,604,620,ink(0x8388c5),0.76)
    glow(1250,358,630,510,ink(0xfa9b48),0.87)
    for k in 0..<4 {
        group {
            let i=C(k)
            let p=NSBezierPath()
            p.move(to:.init(x:-10,y:160+i*62))
            p.curve(to:.init(x:1210,y:45+i*100), controlPoint1:.init(x:462,y:658+i*64),controlPoint2:.init(x:824,y:49+i*155))
            p.line(to:.init(x:1210,y:H)); p.line(to:.init(x:-10,y:H));p.close()
            ink(0xffefd4,0.38).setStroke();p.lineWidth=2;p.stroke()
            p.addClip()
            grad(.init(x:0,y:0,width:W,height:H),[0x868bad,0x333349,0x10111b,0x1e1a22,0xad6b41],9)
            glow(42,160+i*60,350,146,ink(0xb9c4ff),0.61)
            glow(1150,40+i*100,310,165,ink(0xffca96),0.8)
        }
    }
    let bg=NSGradient(starting:ink(0x0c0c11,0),ending:ink(0x0c0c11))!
    bg.draw(in:CGRect(x:0,y:295,width:W,height:258),angle:90)
    box(0,552,W,108,0,ink(0x0c0c11))
}
func artwork(_ studio:Bool) {
    let frame=CGRect(x:0,y:0,width:288,height:236)
    NSBezierPath(roundedRect:frame,xRadius:10,yRadius:10).addClip()
    if studio {
        grad(frame,[0x38223c,0xb64c38,0xffae51,0xffdea6],100)
        glow(155,102,146,134,ink(0xffae57),0.96)
        dot(147,93,60,ink(0xffedb5))
        for i in 0...7 {
            let p=NSBezierPath()
            p.move(to:.init(x:-4,y:240))
            for x in stride(from:0,through:290,by:2){
                let u=C(x),v=C(i)
                let y=112+v*15+17*sin(u/63+v*0.77)+9*cos(u/35-v*1.72)+2*sin(u/8+v)
                p.line(to:.init(x:u,y:y))
            }
            p.line(to:.init(x:290,y:240));p.close()
            ink([0xef9954,0xe27949,0xc45b41,0x99403e,0x74303b,0x502535,0x351e2f,0x28192b][i]).setFill();p.fill()
        }
        words("STUDIO   /   02",16,202,12,ink(0xffedd2),.medium,false,true)
    } else {
        grad(frame,[0x182b48,0x144955,0x0d2937],42)
        glow(219,70,176,154,ink(0x4ca193),0.64)
        for j in 0..<42 {
            let p=NSBezierPath()
            for i in 0...160 {
                let t=C(i)*CGFloat.pi/80
                let r=(C(j)*5+8)*(1+0.12*sin(3*t+0.7)+0.085*cos(5*t+C(j)*0.07))
                let pt=CGPoint(x:167+cos(t)*r+0.27*r*sin(t),y:99+sin(t)*r*0.75)
                if i==0 { p.move(to:pt) } else {p.line(to:pt)}
            }
            p.close();ink(0x92e5cc,j%5==0 ? 0.78:0.39).setStroke();p.lineWidth=j%5==0 ? 1.15:0.63;p.stroke()
        }
        dot(167,99,10,ink(0x94ffda,0.27));dot(167,99,4,white)
        box(10,196,129,24,5,ink(0x102935,0.91))
        words("ATLAS   /   01",16,200,12,ink(0xc9fcec),.medium,false,true)
    }
}
func editor(_ studio:Bool) {
    let w:C=782, h:C=398
    let tint=studio ? ink(0xffbc7b):ink(0x95ded3)
    let project=studio ? "Studio" : "Atlas"
    let file=studio ? "sunset.ts" : "terrain.ts"
    group {
        gc.setShadow(offset:.init(width:0,height:14),blur:32,color:ink(0x030310,0.62).cgColor)
        box(0,0,w,h,17,ink(0x16171b))
    }
    rim(0,0,w,h,17,ink(0xffffff,0.18))
    for (i,c) in [0xff605a,0xffbd44,0x29c940].enumerated(){dot(23+C(i)*20,22,6,ink(c))}
    box(228,8,326,28,8,ink(0x232429))
    words(project,391,13,14,ink(0xe1e1e4),.medium,true)
    box(0,44,w,1,0,ink(0xffffff,0.08))
    box(16,45,138,2,1,tint)
    words("TS",30,57,13,ink(0x89bdea),.semibold,false,true)
    words(file,58,55,14,white)
    words("×",132,54,16,muted)
    words("Preview",479,55,14,muted,.medium)
    box(459,45,1,251,0,ink(0xffffff,0.08))
    box(0,83,w,1,0,ink(0xffffff,0.07))
    group(477,96,0.99){ artwork(studio) }
    let lines=studio ? ["import { sky } from './light'","","export const scene = {","  time: 'golden hour',","  sun: { x: 147, y: 93 },","  layers: 8,","}","","sky.render(scene)"] : ["import { map } from './atlas'","","export const terrain = {","  view: 'contours',","  peak: { x: 167, y: 99 },","  lines: 42,","}","","map.draw(terrain)"]
    for (i,l) in lines.enumerated(){
        let y=C(i)*22+99
        words(String(i+1),25,y,14,ink(0x727581),.regular,false,true)
        let str=NSMutableAttributedString(string:l,attributes:[.font:NSFont.monospacedSystemFont(ofSize:15,weight:.regular),.foregroundColor:ink(0xcdcfe1)])
        for (reg,color) in [("import|export|from|const",ink(0xc6a4ed)),("'[^']*'|[0-9]+",tint),("render|draw|scene|terrain",ink(0x88beff))] {
            for match in try! NSRegularExpression(pattern:reg).matches(in:l,range:NSRange(location:0,length:str.length)){
                str.addAttribute(.foregroundColor,value:color,range:match.range)
            }
        }
        str.draw(at:CGPoint(x:56,y:y))
    }
    box(16,305,426,1,0,ink(0xffffff,0.12))
    words("TERMINAL",25,318,11,muted,.medium)
    words(studio ? "Render the full scene?  [y/n]" : "✓  18 tests passed",25,344,16,tint,.medium,false,true)
    words(studio ? "sunset.png    ·    1600 × 1000" : "terrain.png    ·    1600 × 1000",479,345,12,muted)
}

func sprite(_ width:C,_ height:C,_ draw:()->Void)->NSImage {
    let n=Int(width*zoom),m=Int(height*zoom)
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:m,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.saveGraphicsState()
    ctx.cgContext.translateBy(x:0,y:C(m))
    ctx.cgContext.scaleBy(x:zoom,y:-zoom)
    NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx.cgContext,flipped:true)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    let image=NSImage(size:NSSize(width:width,height:height))
    image.addRepresentation(rep)
    return image
}
func stamp(_ image:NSImage,_ x:C=0,_ y:C=0,_ scale:C=1,_ a:C=1){
    image.draw(in:NSRect(x:x,y:y,width:image.size.width*scale,height:image.size.height*scale),from:.zero,operation:.sourceOver,fraction:a,respectFlipped:true,hints:nil)
}
let backdrop=sprite(W,H,wall)
let projects=[false,true].map { flag in sprite(880,500){group(48,38){editor(flag)}} }
func ease(_ t:C,_ start:C,_ d:C)->C {
    let u=max(0,min(1,(t-start)/d))
    return u*u*u*(10+u*(-15+6*u))
}
func span(_ t:C,_ start:C,_ stop:C,_ fade:C)->C {
    ease(t,start,fade)-ease(t,stop,fade)
}
func notch(_ t:C,_ open:C,_ selected:C,_ second:Bool) {
    let w=216+404*open
    let h=38+274*open
    let left=600-w/2
    let path=NSBezierPath(roundedRect:.init(x:left,y:-44,width:w,height:h+44),xRadius:21+9*open,yRadius:21+9*open)
    let light = (1-cos((t-1.6)*CGFloat.pi/3.8))*0.5
    glow(600,h,w*0.68,70,ink(0x000000),0.58)
    glow(755-light*310,h,240,52,ink(0xa2acd4),open*0.67)
    glow(445+light*310,h,236,48,ink(0xff9134),open*0.85)
    glow(445+light*310,h,139,17,ink(0xffdda8),open*0.88)
    NSColor.black.setFill();path.fill()
    for sign:C in [-1,1] {
        group(600+sign*w/2,0) {
            gc.scaleBy(x:sign,y:1)
            let p=NSBezierPath()
            p.move(to:.init(x:-1,y:0));p.line(to:.init(x:13,y:0))
            p.curve(to:.init(x:0,y:13),controlPoint1:.init(x:4,y:0),controlPoint2:.init(x:0,y:4))
            p.line(to:.init(x:-1,y:13));p.close();NSColor.black.setFill();p.fill()
        }
    }
    dot(600,18,6,ink(0x171820));dot(599,17,2,ink(0x394263))
    let dotAlpha=(1-open)*span(t,0.35,11.38,0.32)
    if dotAlpha>0 {
        glow(686,19,17,17,amber,dotAlpha*0.46)
        dot(686,19,5,amber.withAlphaComponent(dotAlpha))
    }
    if open<0.03 {return}
    group {
        path.addClip()
        let opacity=ease(open,0.30,0.70)
        gc.setAlpha(opacity);gc.beginTransparencyLayer(auxiliaryInfo:nil)
        gc.translateBy(x:0,y:-16*(1-open))
        let slot=second ? 0:1
        let hi:C=137
        box(305,hi-38,590,76,15,ink(0x221b13))
        box(305,hi-38,590,76,15,ink(0xffbb58,0.12*(second ? 0:selected)))
        for (i,name) in ["Atlas","Studio","Folio","Beacon"].enumerated() {
            let y:C=[62,137,205,263][i]
            let active=i==1
            let col=active ? amber:ink(0x989daf)
            if active {
                box(331,y-8,4,16,2,col);box(339,y-8,4,16,2,col)
            } else {
                rim(329,y-7,14,14,7,col,1.7)
            }
            words(name,366,y-13,21,white,.medium)
            if active {
                words("Approve the full render",502,y-25,19,white,.medium)
                words("The preview is ready.",502,y+3,17,ink(0xd0bfa9))
            } else {
                words([ "Tests passed","Preview ready","Checking layout","Turn finished"][i],502,y-12,18,muted)
            }
            let pressed=i==slot ? selected:0
            let scale=1+0.12*pressed
            group(850,y,scale){
                if pressed>0 {glow(0,0,45,38,amber,pressed*0.42)}
                box(-16,-16,32,32,8,pressed>0.3 ? amber:ink(active ? 0x453526:0x1d1e22))
                words(String(i+1),0,-11,18,pressed>0.3 ? .black : col,.medium,true,true)
            }
        }
        gc.endTransparencyLayer()
    }
}
func pointer(_ x:C,_ y:C,_ alpha:C) {
    group(x,y,1,alpha){
        gc.setShadow(offset:CGSize(width:0,height:2),blur:4,color:ink(0,0.6).cgColor)
        let p=NSBezierPath()
        for (i,pt) in [(0,0),(1,25),(7,19),(13,30),(18,27),(12,17),(21,17)].enumerated(){
            let v=CGPoint(x:pt.0,y:pt.1)
            if i==0 { p.move(to:v) } else {p.line(to:v)}
        }
        p.close();NSColor.black.setFill();p.fill();white.setStroke();p.lineWidth=1.8;p.lineJoinStyle = .round;p.stroke()
    }
}
func frame(_ t:C) {
    stamp(backdrop)
    let focus=span(t,4.76,9.98,0.92)
    let expanded=span(t,1.5,4.69,0.48)+span(t,7.36,9.93,0.48)
    let push=span(t,1.16,4.72,0.75)+span(t,7.04,9.94,0.75)
    let switchA=span(t,4.23,4.71,0.19)
    let switchB=span(t,9.46,9.95,0.19)
    let peel=sin(focus*CGFloat.pi)
    func drawProject(_ i:Int,_ progress:C) {
        let factor=0.76+progress*0.24-0.08*peel
        let dir:C=i==0 ? -1:1
        let x=600+dir*(311*(1-progress)+268*peel)
        let y=292+(1-progress)*5+push*70
        stamp(projects[i],x-439*factor,y-237*factor,factor,0.58+0.42*progress)
    }
    if focus<0.5 {drawProject(1,focus);drawProject(0,1-focus)}
    else {drawProject(0,1-focus);drawProject(1,focus)}
    if push>0 {
        box(0,0,W,H,0,ink(0x080912,0.68*push))
    }
    let zoomIn=1+0.30*push
    group(600*(1-zoomIn),0,zoomIn){
        notch(t,expanded,switchA+switchB,t>=6.8)
    }
    let toward=span(t,0.49,4.96,0.89)+span(t,6.45,10.17,0.9)
    pointer(902-274*toward-79*sin(CGFloat.pi*toward),269-257*toward,1-push)
    let labelTimes:[C]=[0,1.65,3.83,5.24,7.5,9.05,10.5,12]
    let captions=["Hover over the notch","Find the waiting project","Press 2","You’re in Studio","One more jump","Press 1","Back to Atlas"]
    let index=labelTimes.lastIndex(where:{$0<=t}) ?? 0
    let age=t-labelTimes[index], left=labelTimes[index+1]-t
    let show=ease(age,0,0.21)*ease(left,0,0.17)
    box(0,542,W,118,0,ink(0x0c0c11))
    box(38,542,W-76,1,0,ink(0xffffff,0.11))
    perchIcon(42,577,48)
    words("Perch",103,583,28,white,.semibold)
    words("SIMULATION",1091,592,15,ink(0xbcbcc6),.medium,true,true)
    let keyOn=index==2 || index==5
    group(600,601+9*(1-show),1,show){
        if keyOn {
            let hit=max(switchA,switchB)
            words("Press",-76,-19,30,white,.medium)
            group(48,0,1-0.12*hit){
                box(-26,-25,52,53,12,ink(0x635140))
                box(-26,-25+hit*4,52,48,12,hit>0.4 ? amber:ink(0x31271e))
                words(index==2 ? "2":"1",0,-19+hit*4,28,hit>0.4 ? .black:amber,.semibold,true,true)
            }
        } else {words(captions[index],0,-18,30,white,.medium,true)}
    }
}

let preview = CommandLine.arguments.contains("--stills")
let n=Int(W*zoom), m=Int(H*zoom)
if preview {
    for tick in [0,30,75,136,182,251,300,340] {
        save(1200,660,"build/film/shot-\(tick).png"){frame(C(tick)/C(fps))}
    }
} else {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:m,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:n*4,bitsPerPixel:32)!
    let ctx=NSGraphicsContext(bitmapImageRep:bitmap)!
    ctx.cgContext.translateBy(x:0,y:C(m))
    ctx.cgContext.scaleBy(x:zoom,y:-zoom)
    NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx.cgContext,flipped:true)
    for i in 0..<(seconds*fps){
        autoreleasepool{
            frame(C(i)/C(fps))
            FileHandle.standardOutput.write(Data(bytesNoCopy:bitmap.bitmapData!,count:n*m*4,deallocator:.none))
        }
    }
}
