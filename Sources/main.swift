import AppKit
import ApplicationServices

final class RowButton: NSButton {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner as? RowButton === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil))
    }
    override func mouseEntered(with event:NSEvent) {
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
    }
    override func mouseExited(with event:NSEvent) { layer?.backgroundColor = nil }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    var key: ((NSEvent) -> Void)?
    override func keyDown(with event: NSEvent) { key?(event) }
}

struct Row {
    let title: String
    let subtitle: String
    var request: String? = nil
}

final class Perch: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let panel = Panel(contentRect: .zero,styleMask: [.borderless,.nonactivatingPanel],backing: .buffered,defer: false)
    let menu = NSMenu()
    var targets = [Target]()
    var rows = [Row]()
    var pages = Pages(0)
    var hover = !UserDefaults.standard.bool(forKey:"disableHover")
    var entered: Date?
    var exited: Date?
    var blocked = false
    var demo = false
    var originScreen: NSScreen?
    var timer: Timer?
    var tracking = false
    var last: [AXUIElement] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let icon = NSImage(size:NSSize(width:18,height:18),flipped:true) { _ in
            NSColor.black.setFill()
            for rect in [NSRect(x:1,y:3,width:10,height:2),
                         NSRect(x:1,y:8,width:16,height:2),
                         NSRect(x:1,y:13,width:13,height:2)] {
                NSBezierPath(roundedRect:rect,xRadius:1,yRadius:1).fill()
            }
            NSBezierPath(ovalIn:NSRect(x:13,y:2,width:4,height:4)).fill()
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Perch"
        item.button?.image = icon
        item.button?.toolTip = "Perch • Click for windows, right-click for options"
        item.button?.target = self
        item.button?.action = #selector(menuClick)
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        add("Show VS Code windows",#selector(showWindows))
        add("Try simulated activity",#selector(showDemo))
        add("Open at top edge",#selector(toggle)).state = hover ? .on : .off
        add("Accessibility settings…",#selector(settings))
        menu.addItem(.separator())
        add("Quit Perch",#selector(quit))
        panel.delegate = self
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.key = { [weak self] in self?.key($0) }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1,repeats: true) { [weak self] _ in self?.tick() }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(closePanel),name:NSWorkspace.willSleepNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(closePanel),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        #if PERCH_SMOKE
        DispatchQueue.main.async {
            self.showDemo()
            precondition(self.panel.isVisible && self.targets.isEmpty && self.rows.count == 4)
            let v = self.panel.contentView!
            let rep = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/panel.png"))
            let event = NSEvent.keyEvent(with:.keyDown, location:.zero,modifierFlags:[],timestamp:0,windowNumber:self.panel.windowNumber,context:nil,characters:"2",charactersIgnoringModifiers:"2",isARepeat:false,keyCode:19)!
            self.panel.keyDown(with:event)
            precondition(!self.panel.isVisible && self.demo)
            print("Panel rendered. Simulated digit dismissed demo without selecting a real window.")
            NSApp.terminate(nil)
        }
        #else
        if !AXIsProcessTrusted() { showWindows() }
        #endif
    }

    @discardableResult func add(_ name:String,_ action:Selector) -> NSMenuItem {
        let entry = menu.addItem(withTitle:name,action:action,keyEquivalent:"")
        entry.target = self
        return entry
    }
    @objc func menuClick() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSEvent.modifierFlags.contains(.control) {
            closePanel()
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else if panel.isVisible { closePanel() } else { showWindows() }
    }
    @objc func toggle(_ sender:NSMenuItem) {
        hover.toggle()
        UserDefaults.standard.set(!hover,forKey:"disableHover")
        sender.state = hover ? .on : .off
    }
    @objc func settings() {
        closePanel()
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func showWindows() { show(false,fromEdge:false) }
    @objc func showDemo() { show(true,fromEdge:false) }
    @objc func closePanel() {
        blocked = true
        entered = nil
        exited = nil
        tracking = false
        panel.orderOut(nil)
    }
    func windowDidResignKey(_ notification:Notification) { if panel.isVisible { closePanel() } }
    func tick() {
        guard hover else { return }
        let point = NSEvent.mouseLocation
        if panel.isVisible {
            if tracking && !panel.frame.insetBy(dx:-10,dy:-10).contains(point) {
                if exited == nil { exited = Date() }
                if let time = exited, Date().timeIntervalSince(time) > 0.42 { closePanel() }
            } else { exited = nil }
            return
        }
        guard let screen = NSScreen.screens.first(where: {$0.frame.contains(point)}),
              abs(screen.frame.midX-point.x) < 84, screen.frame.maxY-point.y < max(7,screen.safeAreaInsets.top),
              NSEvent.pressedMouseButtons == 0 else { entered=nil;blocked=false;return }
        if blocked { return }
        if entered == nil { entered=Date() }
        if let time=entered,Date().timeIntervalSince(time) >= 0.32 { show(false,fromEdge:true) }
    }
    func show(_ simulated:Bool,fromEdge:Bool) {
        demo = simulated
        tracking = fromEdge
        originScreen = NSScreen.screens.first(where: {$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main
        targets = simulated ? [] : Target.discover()
        let previous = last
        func rank(_ t:Target) -> Int { previous.firstIndex(where:{ CFEqual($0,t.element) }) ?? Int.max }
        targets.sort { rank($0) < rank($1) }
        if !demo { last = targets.map(\.element) }
        rows = targets.map { Row(title:$0.label.name,subtitle:$0.label.detail) }
        if demo {
            rows = [Row(title:"Atlas",subtitle:"Running tests"),Row(title:"Studio",subtitle:"The preview is ready.",request:"Approve the full render"),Row(title:"Folio",subtitle:"Checking the layout"),Row(title:"Beacon",subtitle:"Turn finished")]
        }
        pages = Pages(rows.count)
        drawPanel()
        panel.makeKeyAndOrderFront(nil)
    }
    func key(_ event:NSEvent) {
        guard !event.isARepeat, event.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty else { return }
        switch event.keyCode {
        case 53: closePanel()
        case 123: changePage(-1)
        case 124: changePage(1)
        default:
            if let number = Int(event.charactersIgnoringModifiers ?? ""),let idx = pages.target(number) { select(idx) }
            else { closePanel() }
        }
    }
    @objc func clicked(_ button:NSButton) { select(button.tag) }
    func select(_ idx:Int) {
        closePanel()
        guard !demo,targets.indices.contains(idx) else { return }
        targets[idx].focus { [weak self] ok in
            if !ok {
                self?.item.button?.title = "Check window"
                DispatchQueue.main.asyncAfter(deadline:.now()+3) { self?.item.button?.title = "" }
            }
        }
    }
    @objc func back() { changePage(-1) }
    @objc func next() { changePage(1) }
    func changePage(_ step:Int) { pages.move(step);drawPanel() }

    func drawPanel() {
        guard let screen = originScreen else { return }
        let width:CGFloat = min(452,screen.frame.width-12)
        let top = max(30,screen.safeAreaInsets.top)
        let visible = (1...9).compactMap { pages.target($0) }
        let height = top+10+CGFloat(visible.reduce(0){$0+(rows[$1].request == nil ? 42:60)})+(rows.isEmpty ? 76:0)+(demo || pages.total>1 ? 32:0)
        let view = NSView(frame:NSRect(x:0,y:0,width:width,height:height))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(calibratedWhite:0.083,alpha:1).cgColor
        view.layer?.cornerRadius = 19
        view.layer?.maskedCorners = [.layerMinXMinYCorner,.layerMaxXMinYCorner]
        let gray = NSColor(calibratedWhite:0.72,alpha:1)
        let amber = NSColor(calibratedRed:0.97,green:0.76,blue:0.46,alpha:1)
        func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ size:CGFloat,_ color:NSColor,_ bold:Bool=false) {
            let field = NSTextField(labelWithString:text)
            field.frame = NSRect(x:x,y:y-9,width:w,height:18)
            field.font = .systemFont(ofSize:size,weight:bold ? .medium:.regular)
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines = 1
            field.textColor = color
            view.addSubview(field)
        }
        func button(_ title:String,_ rect:NSRect,_ action:Selector) -> NSButton {
            let b = RowButton(title:title,target:self,action:action)
            b.wantsLayer = true
            b.layer?.cornerRadius = 9
            b.frame = rect
            b.isBordered = false
            b.contentTintColor = amber
            b.setButtonType(.momentaryChange)
            view.addSubview(b)
            return b
        }
        var y = height-top
        if rows.isEmpty {
            let allowed = AXIsProcessTrusted()
            label(allowed ? "No VS Code windows found" : "Give Perch Accessibility access to switch windows.",18,y-16,width-32,13,.white,true)
            if allowed { label("Open a VS Code window, then try again.",18,y-44,width-30,12,gray) }
            else { _ = button("Open Accessibility settings…",NSRect(x:10,y:y-64,width:215,height:28),#selector(settings)) }
        }
        for (slot,i) in visible.enumerated() {
            let row = rows[i]
            let h:CGFloat = row.request == nil ? 42:60
            y -= h
            let rect = NSRect(x:8,y:y,width:width-16,height:h)
            if row.request != nil {
                let tint = NSView(frame:rect)
                tint.wantsLayer=true
                tint.layer?.cornerRadius=10
                tint.layer?.backgroundColor=amber.withAlphaComponent(0.09).cgColor
                view.addSubview(tint)
            }
            let mid = y+h/2
            label(row.request == nil ? "◦":"Ⅱ",19,mid,18,14,row.request == nil ? gray:amber)
            label(row.title,40,mid,121,13,.white,true)
            if let request = row.request { label(request,166,mid+10,width-210,13,.white,true) }
            label(row.subtitle,166,mid-(row.request == nil ? 0:10),width-210,12,gray)
            let cap = NSView(frame:NSRect(x:width-40,y:mid-11,width:22,height:22))
            cap.wantsLayer = true
            cap.layer?.cornerRadius = 5
            cap.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.075).cgColor
            view.addSubview(cap)
            label(String(slot+1),width-35,mid-1,18,13,row.request == nil ? gray:amber,true)
            let b = button("",rect,#selector(clicked(_:)))
            b.tag=i
            b.toolTip=[row.title,row.subtitle].joined(separator:" — ")
            b.setAccessibilityLabel("\(slot+1) \(row.title) \(row.request ?? "") \(row.subtitle)")
        }
        if demo { label("Simulated activity   ·   Esc to close",20,20,width-40,12,amber) }
        if pages.total>1 {
            _ = button("‹",NSRect(x:12,y:6,width:30,height:28),#selector(back))
            label("\(pages.index+1) / \(pages.total)",50,20,98,12,gray)
            _ = button("›",NSRect(x:136,y:6,width:30,height:28),#selector(next))
        }
        panel.contentView=view
        panel.setFrame(NSRect(x:screen.frame.midX-width/2,y:screen.frame.maxY-height,width:width,height:height),display:true)
    }
}

let app = NSApplication.shared
let delegate = Perch()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
