import AppKit
import QuartzCore

// An input-transparent child lets the light spill onto the desktop without
// extending the switcher's hit area or changing which window has focus.
final class Reflection: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    private let canvas = NSView(frame:.zero)
    private let light = CALayer()

    init() {
        super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        collectionBehavior = [.transient,.ignoresCycle,.fullScreenAuxiliary]
        canvas.wantsLayer = true
        contentView = canvas
        canvas.layer?.addSublayer(light)
    }

    private func pool(_ color:NSColor, _ radius:CGFloat, _ depth:CGFloat,
                      _ strength:CGFloat, _ a:CGFloat, _ b:CGFloat, _ duration:Double) {
        let p = CAGradientLayer()
        p.type = .radial
        // Keep the travel distance independent of the softer halo.
        let spread: CGFloat = duration == 0 ? 1 : 1.48
        p.bounds = CGRect(x:0,y:0,width:radius*2*spread,height:depth*2)
        p.startPoint = CGPoint(x:0.5,y:0.5)
        p.endPoint = CGPoint(x:1,y:1)
        // Smooth both the center and the outer edge of the light.
        p.colors = (0...32).map { index -> CGColor in
            let t = CGFloat(index)/32
            let alpha = pow(1-t*t, 3) * strength
            return color.withAlphaComponent(alpha).cgColor
        }
        let range = max(0,light.bounds.width - 2*radius)
        let x = radius + a*range
        p.position = CGPoint(x:x,y:light.bounds.height-10)
        light.addSublayer(p)
        if duration > 0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let drift = CABasicAnimation(keyPath:"position.x")
            drift.fromValue = x
            drift.toValue = radius + b*range
            drift.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            drift.duration = duration
            drift.autoreverses = true
            drift.repeatCount = .infinity
            p.add(drift,forKey:"drift")
        }
    }

    func follow(_ host:NSPanel, opening:Bool) {
        let rect = host.frame
        let w = rect.width
        let h:CGFloat = 50
        setFrame(NSRect(x:rect.minX,y:rect.minY-h+10,width:w,height:h),display:false)
        if !opening && parent === host && light.bounds.width == w && light.animation(forKey:"visibility") == nil { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        light.frame = CGRect(x:0,y:0,width:w,height:h)
        light.sublayers = nil
        let edges = CAGradientLayer()
        edges.frame = light.bounds
        edges.startPoint = CGPoint(x:0,y:0.5)
        edges.endPoint = CGPoint(x:1,y:0.5)
        edges.colors = [0,0.16,0.84,1,1,0.84,0.16,0].map { NSColor.black.withAlphaComponent($0).cgColor }
        edges.locations = [0,0.04,0.12,0.16,0.84,0.88,0.96,1]
        light.mask = edges
        let amber = NSColor(srgbRed:1,green:0.54,blue:0.10,alpha:1)
        let cream = NSColor(srgbRed:1,green:0.92,blue:0.76,alpha:1)
        let slate = NSColor(srgbRed:0.55,green:0.57,blue:0.76,alpha:1)
        pool(.black,w*0.50,39,0.52,0.5,0.5,0)
        pool(slate,w*0.31,37,0.47,1,0,4.2)
        pool(amber,w*0.29,38,0.43,0,1,3.8)
        pool(amber,w*0.18,23,0.51,0.12,0.88,3.8)
        pool(cream,w*0.13,13,0.40,0.16,0.84,3.8)
        light.removeAnimation(forKey:"visibility")
        if opening && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            fade.values = [0,0,1]
            fade.keyTimes = [0,0.44,1]
            fade.duration = 0.41
            light.add(fade,forKey:"visibility")
        }
        CATransaction.commit()
        if parent == nil { host.addChildWindow(self,ordered:.below) }
    }

    func fadeOut() {
        let fade = CABasicAnimation(keyPath:"opacity")
        fade.fromValue = light.presentation()?.opacity ?? 1
        fade.toValue = 0
        fade.duration = 0.075
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        light.add(fade,forKey:"visibility")
    }

    func detach() {
        parent?.removeChildWindow(self)
        orderOut(nil)
        light.sublayers = nil
    }
}
