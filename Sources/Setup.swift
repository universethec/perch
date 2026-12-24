import AppKit
import ApplicationServices

enum SetupStage {
    case invite, checking, ready

    var title: String {
        switch self {
        case .invite: return "Perch"
        case .checking: return "Enable Perch"
        case .ready: return "Perch is ready"
        }
    }
    var explanation: String {
        switch self {
        case .invite: return "Give Perch Accessibility access to switch VS Code windows with a single key."
        case .checking: return "Turn on Perch. Already on? Use − to remove its entry, then + to add it from Applications."
        case .ready: return "Hover here and press a number to jump to the matching VS Code window."
        }
    }
    var button: String {
        switch self {
        case .invite: return "Open Accessibility"
        case .checking: return "Reopen Settings"
        case .ready: return "Show windows"
        }
    }
}

final class SetupButton: NSButton {
    override func mouseEntered(with event: NSEvent) { alphaValue = 0.83 }
    override func mouseExited(with event: NSEvent) { alphaValue = 1 }
}

extension Perch {
    func presentSetup(_ stage: SetupStage, takeFocus: Bool) {
        guard let screen = originScreen ?? NSScreen.main else { return }
        setup = stage
        tracking = false
        demo = false
        rows = []
        targets = []
        pages = Pages(0)
        let width: CGFloat = min(352, screen.frame.width - 44)
        let height = max(28, screen.safeAreaInsets.top) + 128
        let view = NSView(frame:NSRect(x:0,y:0,width:width,height:height))
        let accent = NSColor(srgbRed:1,green:0.76,blue:0.43,alpha:1)
        let muted = NSColor(srgbRed:0.70,green:0.7,blue:0.74,alpha:1)
        func label(_ text:String,_ rect:NSRect,_ font:NSFont,_ color:NSColor) {
            let field = NSTextField(wrappingLabelWithString:text)
            field.frame = rect
            field.font = font
            field.textColor = color
            field.isSelectable = false
            view.addSubview(field)
        }

        // Echo the app mark at menu bar scale, with a live amber point.
        let mark = NSImage(size:NSSize(width:21,height:20),flipped:true) { _ in
            for (i,w) in [12,20,16].enumerated() {
                (i == 1 ? NSColor.white : muted).setFill()
                let rect = NSRect(x:0,y:3+CGFloat(i)*6,width:CGFloat(w),height:2)
                NSBezierPath(roundedRect:rect,xRadius:1,yRadius:1).fill()
            }
            accent.setFill()
            NSBezierPath(ovalIn:NSRect(x:15,y:1.5,width:5,height:5)).fill()
            return true
        }
        let logo = NSImageView(frame:NSRect(x:21,y:100,width:21,height:20))
        logo.image = mark
        view.addSubview(logo)
        label(stage.title,NSRect(x:49,y:99,width:width-150,height:21),
              .systemFont(ofSize:14,weight:.semibold),.white)
        for i in 0..<3 {
            let x = width-89+CGFloat(i)*24
            let key = NSView(frame:NSRect(x:x,y:100,width:20,height:20))
            key.wantsLayer = true
            key.layer?.cornerRadius = 5
            key.layer?.backgroundColor = (i == 1 ? accent.withAlphaComponent(0.17) : NSColor.white.withAlphaComponent(0.09)).cgColor
            key.setAccessibilityElement(false)
            view.addSubview(key)
            let digit = NSTextField(labelWithString:String(i+1))
            digit.frame = NSRect(x:0,y:2,width:20,height:15)
            digit.alignment = .center
            digit.font = .monospacedDigitSystemFont(ofSize:11,weight:.medium)
            digit.textColor = i == 1 ? accent : muted
            digit.setAccessibilityElement(false)
            key.addSubview(digit)
        }
        label(stage.explanation,NSRect(x:20,y:47,width:width-40,height:43),
              .systemFont(ofSize:12.5),muted)
        let later = SetupButton(title:"Later",target:self,action:#selector(closePanel))
        later.frame = NSRect(x:10,y:14,width:53,height:29)
        later.isBordered = false
        later.attributedTitle = NSAttributedString(string:"Later",attributes:[.foregroundColor:muted,.font:NSFont.systemFont(ofSize:12,weight:.medium)])
        later.keyEquivalent = "\u{1b}"
        view.addSubview(later)
        let primary = SetupButton(title:stage.button,target:self,action:#selector(continueSetup))
        let caption = stage.button + (stage == .ready ? "  →" : "  ↗")
        let title = NSAttributedString(string:caption,attributes:[.foregroundColor:accent,.font:NSFont.systemFont(ofSize:12,weight:.medium)])
        let w = ceil(title.size().width)+26
        primary.frame = NSRect(x:width-18-w,y:14,width:w,height:29)
        primary.isBordered = false
        primary.attributedTitle = title
        primary.wantsLayer = true
        primary.layer?.backgroundColor = accent.withAlphaComponent(0.135).cgColor
        primary.layer?.cornerRadius = 9

        primary.setAccessibilityLabel(stage.button)
        primary.keyEquivalent = "\r"
        view.addSubview(primary)
        for button in [later,primary] {
            button.addTrackingArea(NSTrackingArea(rect:button.bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:button,userInfo:nil))
        }
        mount(view,on:screen)
        if takeFocus { displayNotch() }
    }

    @objc func continueSetup() {
        guard setup != nil else { return }
        if isTrusted { showWindows(); return }
        presentSetup(.checking,takeFocus:false)
        openAccessibility()
    }

    func openAccessibility() {
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func refreshSetup() {
        guard let stage = setup, panel.isVisible else { return }
        if isTrusted && stage != .ready { presentSetup(.ready,takeFocus:false) }
        else if !isTrusted && stage == .ready { presentSetup(.invite,takeFocus:false) }
    }
}
