import AppKit
import QuartzCore

// Draw from the display edge. The two small concave curves join the
// physical camera housing to the expanded panel without a window rim.
final class NotchSurface: NSView {
    static func outline(in frame: CGRect, width: CGFloat, height: CGFloat) -> CGPath {
        let left = frame.midX - width/2, right = frame.midX + width/2
        let top = frame.maxY, bottom = top-height
        let shoulder: CGFloat = min(10, height/4)
        let radius: CGFloat = min(24, height*0.42)
        let path = CGMutablePath()
        path.move(to: CGPoint(x:left-shoulder,y:top))
        path.addQuadCurve(to: CGPoint(x:left,y:top-shoulder),control: CGPoint(x:left,y:top))
        path.addLine(to: CGPoint(x:left,y:bottom+radius))
        path.addCurve(to: CGPoint(x:left+radius,y:bottom),
                      control1: CGPoint(x:left,y:bottom+radius*0.36),
                      control2: CGPoint(x:left+radius*0.36,y:bottom))
        path.addLine(to: CGPoint(x:right-radius,y:bottom))
        path.addCurve(to: CGPoint(x:right,y:bottom+radius),
                      control1: CGPoint(x:right-radius*0.36,y:bottom),
                      control2: CGPoint(x:right,y:bottom+radius*0.36))
        path.addLine(to: CGPoint(x:right,y:top-shoulder))
        path.addQuadCurve(to: CGPoint(x:right+shoulder,y:top),control: CGPoint(x:right,y:top))
        path.closeSubpath()
        return path
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.addPath(Self.outline(in:bounds,width:bounds.width-20,height:bounds.height))
        ctx.fillPath()
    }

    private var aperture: CAShapeLayer?
    private var rest: CGPath?

    func reveal(on screen: NSScreen, opening: Bool) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let layer else { return }
        let cameraWidth: CGFloat
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            cameraWidth = max(1,right.minX-left.maxX)
        } else { cameraWidth = 170 }
        let mask = CAShapeLayer()
        mask.frame = bounds
        let w = bounds.width-20, h = bounds.height
        let closed = Self.outline(in:bounds,width:min(w,cameraWidth),
                                  height:max(24,screen.safeAreaInsets.top))
        let open = Self.outline(in:bounds,width:w,height:h)
        rest = closed
        aperture = mask
        mask.path = open
        let expand = CAKeyframeAnimation(keyPath:"path")
        expand.values = [closed,open,Self.outline(in:bounds,width:w-4,height:h-2),open]
        expand.keyTimes = [0,0.64,0.8,1]
        expand.timingFunctions = [
            CAMediaTimingFunction(controlPoints:0.22,0.72,0.22,1),
            CAMediaTimingFunction(name:.easeInEaseOut),CAMediaTimingFunction(name:.easeInEaseOut)]
        expand.duration = 0.39
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.mask = mask
        guard opening else { CATransaction.commit(); return }
        mask.add(expand,forKey:"morph")
        let appear = CAKeyframeAnimation(keyPath:"opacity")
        appear.values = [0,0,1]
        appear.keyTimes = [0,0.20,1]
        appear.duration = 0.28
        let slide = CABasicAnimation(keyPath:"transform.translation.y")
        slide.fromValue = 10
        slide.toValue = 0
        slide.duration = 0.33
        slide.timingFunction = CAMediaTimingFunction(controlPoints:0.15,0.82,0.22,1)
        subviews.first?.layer?.add(appear,forKey:"appear")
        subviews.first?.layer?.add(slide,forKey:"settle")
        CATransaction.commit()
    }

    func fold() {
        guard let layer, let rest, let aperture else { return }
        let shrink = CABasicAnimation(keyPath:"path")
        shrink.fromValue = aperture.presentation()?.path ?? aperture.path
        shrink.toValue = rest
        shrink.duration = ExitTiming.fold
        shrink.timingFunction = CAMediaTimingFunction(controlPoints:0.26,0.04,0.26,1)
        shrink.fillMode = .forwards
        shrink.isRemovedOnCompletion = false
        aperture.add(shrink,forKey:"morph")
        let dim = CABasicAnimation(keyPath:"opacity")
        dim.fromValue = subviews.first?.layer?.presentation()?.opacity ?? 1
        dim.toValue = 0
        dim.duration = 0.07
        dim.fillMode = .forwards
        dim.isRemovedOnCompletion = false
        subviews.first?.layer?.add(dim,forKey:"fade")
        layer.mask = aperture
    }


}

extension Perch {
    func mount(_ contents: NSView, on screen: NSScreen) {
        hideIndicator()
        let surface = NotchSurface(frame:NSRect(x:0,y:0,width:contents.frame.width+20,height:contents.frame.height))
        surface.wantsLayer = true
        surface.appearance = NSAppearance(named:.darkAqua)
        contents.setFrameOrigin(NSPoint(x:10,y:0))
        surface.addSubview(contents)
        contents.wantsLayer = true
        let opening = !panel.isVisible || closing
        cancelFold()
        let rect = NSRect(x:screen.frame.midX-surface.frame.width/2,
                          y:screen.frame.maxY-surface.frame.height,
                          width:surface.frame.width,height:surface.frame.height)
        panel.setFrame(rect,display:false)
        panel.contentView = surface
        panel.displayIfNeeded()
        surface.reveal(on:screen,opening:opening)
        if panel.isVisible { reflection.follow(panel,opening:opening) }
    }
}
