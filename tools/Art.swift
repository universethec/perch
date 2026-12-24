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
// The top row and its circular indicator share the same centerline.
func perchIcon(_ x:C,_ y:C,_ width:C) {
    let ctx=NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.translateBy(x:x,y:y)
    ctx.scaleBy(x:width/128,y:width/128)
    let tile = NSBezierPath(roundedRect:NSRect(x:1,y:1,width:126,height:126),xRadius:32,yRadius:32)
    let gradient = NSGradient(starting:ink(0x34363d),ending:ink(0x101115))!
    gradient.draw(in:tile,angle:71)
    ink(0x494951).setStroke()
    tile.lineWidth = 2
    tile.stroke()
    let top:C = 38
    let gray = ink(0x9698a3)
    box(26,top-4,49,8,4,gray)
    dot(92,top,10,ink(0xffc16d))
    box(26,59.5,76,9,4.5,ink(0xfff4e3))
    box(26,86,61,8,4,gray)
}
#if !SHOWCASE
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=size*scale
        let suffix=scale==2 ? "@2x" : ""
        save(n,n,"build/Perch.iconset/icon_\(size)x\(size)\(suffix).png"){perchIcon(C(n)*0.085,C(n)*0.085,C(n)*0.83)}
    }
}
save(1024,1024,"assets/icon.png"){ perchIcon(0,0,1024) }
#endif
