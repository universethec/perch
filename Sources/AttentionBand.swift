import AppKit

// One continuous field per group. No overlay intercepts row clicks.
final class AttentionBand: NSView {
    static let action = NSColor(srgbRed:0.956,green:0.879,blue:0.762,alpha:1)
    static let detail = NSColor(srgbRed:0.69,green:0.65,blue:0.60,alpha:1)
    var seams = [CGFloat]()
    var focusY: CGFloat?

    override func hitTest(_ point:NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect:NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        NSBezierPath(roundedRect:bounds,xRadius:16,yRadius:16).addClip()
        NSColor(white:0.057,alpha:1).setFill()
        bounds.fill()
        if let focusY {
            ctx.saveGState()
            ctx.translateBy(x:19,y:focusY)
            ctx.scaleBy(x:205,y:68)
            let colors = [0.105,0.055,0].map { StatusCue.gold.withAlphaComponent($0).cgColor }
            if let light = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                                      colors:colors as CFArray, locations:[0,0.38,1]) {
                ctx.drawRadialGradient(light,startCenter:.zero,startRadius:0,
                                       endCenter:.zero,endRadius:1,options:[])
            }
            ctx.restoreGState()
        }
        let pixel = 1 / max(1,window?.backingScaleFactor ?? 2)
        for seam in seams {
            NSColor.white.withAlphaComponent(0.11).setFill()
            NSRect(x:39,y:seam,width:bounds.width-61,height:pixel).fill()
        }
    }

    static func place(in view:NSView, rects:[NSRect], priorities:[Int], primary:Int?) {
        var i=0
        while i<rects.count {
            guard priorities[i] > 0 else { i += 1; continue }
            let start=i
            while i<rects.count && priorities[i]>0 { i += 1 }
            let frame = rects[start].union(rects[i-1]).insetBy(dx:0,dy:1)
            let band = AttentionBand(frame:frame)
            band.seams = ((start+1)..<i).map { rects[$0].maxY-frame.minY }
            if let primary, (start..<i).contains(primary) {
                band.focusY = rects[primary].midY-frame.minY
            }
            view.addSubview(band)
        }
    }
}
