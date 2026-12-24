import AppKit
import QuartzCore

// Cached vector frames run on the compositor. No redraw timer or polling for animation.
final class StatusCue: NSView {
    enum Style: Hashable { case loop, working, attention, idle, failed, finished, paused }
    static let gold = NSColor(srgbRed:1,green:0.76,blue:0.43,alpha:1)
    static let mint = NSColor(srgbRed:0.47,green:0.88,blue:0.76,alpha:1)
    static let blue = NSColor(srgbRed:0.65,green:0.69,blue:1,alpha:1)
    static let epoch = CACurrentMediaTime()
    private static var frames: [Style:[CGImage]] = [:]

    static func style(_ state:String) -> Style {
        switch state {
        case "paused": return .paused
        case "loop": return .loop
        case "running","active": return .working
        case "followUp","waiting","input","approval": return .attention
        case "error": return .failed
        case "done": return .finished
        default: return .idle
        }
    }

    static func paint(_ style:Style, _ phase:CGFloat) {
        let angle = phase*2*CGFloat.pi
        func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor) {
            color.setFill()
            NSBezierPath(ovalIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
        }
        func stroke(_ path:NSBezierPath,_ width:CGFloat,_ color:NSColor) {
            path.lineWidth=width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            color.setStroke()
            path.stroke()
        }
        switch style {
        case .loop:
            func point(_ a:CGFloat) -> NSPoint {
                NSPoint(x:11+8.5*sin(a),y:11+4.5*sin(2*a))
            }
            let track=NSBezierPath()
            track.move(to:point(0))
            for n in 1...96 { track.line(to:point(CGFloat(n)*CGFloat.pi/48)) }
            stroke(track,1.8,mint.withAlphaComponent(0.65))
            for i in 0...12 {
                let p = point(angle+CGFloat(i)*0.065)
                dot(p.x,p.y,1+CGFloat(i)/17,mint.withAlphaComponent(CGFloat(i+1)/13))
            }
            let p = point(angle+0.78)
            dot(p.x,p.y,1.65,.white)
        case .working:
            for i in 0..<4 {
                let h = 2.5+5*pow((1+sin(angle-CGFloat(i)*1.3))/2,2)
                let x = 5+CGFloat(i)*4
                let bar = NSBezierPath()
                bar.move(to:NSPoint(x:x,y:11-h))
                bar.line(to:NSPoint(x:x,y:11+h))
                stroke(bar,2.4,blue)
            }
        case .attention:
            let intensity = (1-cos(angle))/2
            dot(11,11,5.5+3*intensity,gold.withAlphaComponent(0.035+0.105*(1-intensity)))
            dot(11,11,3.2,gold)
        case .paused:
            NSColor(white:0.62,alpha:1).setFill()
            for x:CGFloat in [7,12] {
                NSBezierPath(roundedRect:NSRect(x:x,y:6,width:3,height:10),xRadius:1.5,yRadius:1.5).fill()
            }
        case .idle:
            stroke(NSBezierPath(ovalIn:NSRect(x:7,y:7,width:8,height:8)),1.5,NSColor(white:0.49,alpha:1))
        case .failed:
            let ex = NSBezierPath()
            ex.move(to:.init(x:11,y:17)); ex.line(to:.init(x:11,y:10))
            stroke(ex,2,gold); dot(11,6,1.25,gold)
        case .finished:
            let check=NSBezierPath()
            check.move(to:.init(x:5,y:11));check.line(to:.init(x:9,y:7));check.line(to:.init(x:17,y:15))
            stroke(check,2,mint)
        }
    }

    private static func images(_ style: Style) -> [CGImage] {
        if let images=frames[style] { return images }
        let count = [Style.loop,.working,.attention].contains(style) ? 72 : 1
        let images = (0..<count).compactMap { i -> CGImage? in
            guard let c = CGContext(data:nil,width:44,height:44,bitsPerComponent:8,bytesPerRow:176,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return nil}
            c.scaleBy(x:2,y:2)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext:c,flipped:false)
            paint(style,CGFloat(i)/CGFloat(count))
            NSGraphicsContext.restoreGraphicsState()
            return c.makeImage()
        }
        frames[style] = images
        return images
    }

    init(_ state:String, mid:CGFloat, primary:Bool) {
        super.init(frame:NSRect(x:24,y:mid-11,width:22,height:22))
        let style = Self.style(state)
        let images = Self.images(style)
        wantsLayer = true
        layer?.contentsScale = 2
        layer?.contents = style == .attention && !primary ? images[images.count/2] : images.first
        setAccessibilityElement(false)
        guard images.count>1, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              style != .attention || primary else { return }
        let a = CAKeyframeAnimation(keyPath:"contents")
        a.values = images
        a.duration = style == .loop ? 1.65 : style == .working ? 1.12 : 2.8
        a.calculationMode = .discrete
        a.repeatCount = .infinity
        a.beginTime = Self.epoch
        layer?.add(a,forKey:"signal")
    }

    required init?(coder:NSCoder) { nil }
}
