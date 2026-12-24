import AppKit

// Extend the right lip of the physical notch. The window never takes focus
// or clicks, so there is no extra menu-bar button or second interaction mode.
final class CameraLight: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    final class Mark: NSView {
        override func draw(_ dirtyRect:NSRect) {
            let w = bounds.width, h = bounds.height
            let lip = NSBezierPath()
            lip.move(to:.init(x:0,y:h))
            lip.line(to:.init(x:w,y:h))
            lip.curve(to:.init(x:w-7,y:h-7),controlPoint1:.init(x:w-5,y:h),controlPoint2:.init(x:w-7,y:h-2))
            lip.line(to:.init(x:w-7,y:13))
            lip.curve(to:.init(x:w-20,y:0),controlPoint1:.init(x:w-7,y:4),controlPoint2:.init(x:w-11,y:0))
            lip.line(to:.zero)
            lip.close()
            NSColor.black.setFill()
            lip.fill()
            let c = NSPoint(x:w-20,y:h/2)
            for (radius,opacity) in [(8.0,0.055),(5.5,0.12),(3.5,1.0)] {
                StatusCue.gold.withAlphaComponent(opacity).setFill()
                NSBezierPath(ovalIn:CGRect(x:c.x-radius,y:c.y-radius,width:2*radius,height:2*radius)).fill()
            }
        }
    }

    init() {
        super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
    }

    static func placement(_ screen:NSScreen) -> NSRect? {
        guard let right = screen.auxiliaryTopRightArea, screen.safeAreaInsets.top > 0 else { return nil }
        let h = screen.safeAreaInsets.top
        return NSRect(x:right.minX-18,y:screen.frame.maxY-h,width:48,height:h)
    }

    func displayIfNeeded(_ pending:Bool) {
        guard pending, let r = NSScreen.screens.compactMap(Self.placement).first else {
            if isVisible { orderOut(nil) }
            return
        }
        guard !isVisible || r != frame else { return }
        setFrame(r,display:false)
        contentView = Mark(frame:NSRect(origin:.zero,size:r.size))
        orderFrontRegardless()
    }
}

extension Perch {
    func hideIndicator() {
        lightGeneration &+= 1
        cameraLight.displayIfNeeded(false)
    }

    func updateIndicator() {
        guard !panel.isVisible, !sleeping, !readingLight, Date() >= nextLightCheck else { return }
        nextLightCheck = Date().addingTimeInterval(3)
        guard isTrusted else { hideIndicator(); return }
        let generation = lightGeneration
        readingLight = true
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let names = Target.discover().map { $0.label.name }
            var pending = false
            if !names.isEmpty {
                let windows = LiveStatus.windows()
                let matched = names.compactMap { WorkspaceInfo.match($0,among:names,snapshots:windows) }
                pending = AttentionLayout.pending(matched)
            }
            DispatchQueue.main.async { [weak self, pending] in
                guard let self else { return }
                self.readingLight = false
                guard generation == self.lightGeneration, !self.panel.isVisible, !self.sleeping else { return }
                self.cameraLight.displayIfNeeded(pending)
            }
        }
    }

    @objc func sleepIndicator() {
        sleeping = true
        hideIndicator()
        closePanel()
    }

    @objc func wakeIndicator() {
        sleeping = false
        nextLightCheck = .distantPast
        updateZones()
    }
}
