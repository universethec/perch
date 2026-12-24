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
    var state = "unknown"
    var workspace: WorkspaceInfo?
    var expanded = false
    var priority = 0
    var finishedAt: Double = 0
}

final class Perch: NSObject, NSApplicationDelegate, NSWindowDelegate {
    lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let panel = Panel(contentRect: .zero,styleMask: [.borderless,.nonactivatingPanel],backing: .buffered,defer: false)
    let menu = NSMenu()
    lazy var shortcut = Shortcut()
    let reflection = Reflection()
    lazy var cameraLight = CameraLight()
    var lightGeneration = 0
    var nextLightCheck = Date.distantPast
    var readingLight = false
    var sleeping = false
    var dividerSlots = Set<Int>()
    var foldWork: DispatchWorkItem?
    var closing: Bool { foldWork != nil }

    func cancelFold() {
        foldWork?.cancel()
        foldWork = nil
        panel.ignoresMouseEvents = false
    }

    func finishClosing() {
        reflection.detach()
        panel.orderOut(nil)
        cancelFold()
        #if !PERCH_SMOKE
        if !demo && !sleeping && isTrusted {
            cameraLight.displayIfNeeded(rows.contains { $0.priority > 0 })
        }
        nextLightCheck = .distantPast
        updateIndicator()
        #endif
    }

    func displayNotch() {
        let opening = !panel.isVisible
        panel.makeKeyAndOrderFront(nil)
        if opening { reflection.follow(panel,opening:true) }
    }

    var targets = [Target]()
    var rows = [Row]()
    var lastActivity = Date.distantPast
    var choosingTerminal = false

    var pages = Pages(0)
    var hover = !UserDefaults.standard.bool(forKey:"disableHover")
    var hoverGate = HoverGate()
    var globalMotion: Any?
    var localMotion: Any?
    var zones: [(NSScreen, HoverZone)] = []
    private var pendingExit: DispatchWorkItem?
    private func cancelExit() {
        pendingExit?.cancel()
        pendingExit = nil
    }

    private func scheduleExit() {
        guard pendingExit == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingExit = nil
            guard self.hover, self.tracking, self.panel.isVisible, !self.closing,
                  !self.choosingTerminal, self.setup == nil,
                  !self.panel.frame.insetBy(dx:-3,dy:-3).contains(NSEvent.mouseLocation) else { return }
            self.closePanel()
        }
        pendingExit = work
        DispatchQueue.main.asyncAfter(deadline:.now()+ExitTiming.grace,execute:work)
    }
    var demo = false
    var originScreen: NSScreen?
    var timer: Timer?
    var tracking = false
    var setup: SetupStage?
    var nextCheck = Date.distantPast
    #if PERCH_SMOKE
    var isTrusted = false
    #else
    var isTrusted: Bool { AXIsProcessTrusted() }
    #endif

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindows()
        return false
    }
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
        #if !PERCH_SMOKE
        configureShortcut()
        #endif
        add("Accessibility settings…",#selector(settings))
        menu.addItem(.separator())
        add("Quit Perch",#selector(quit))
        panel.delegate = self
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.key = { [weak self] in self?.key($0) }
        #if !PERCH_SMOKE
        updateZones()
        let motion: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        globalMotion = NSEvent.addGlobalMonitorForEvents(matching:motion) { [weak self] _ in
            self?.checkPointer()
        }
        localMotion = NSEvent.addLocalMonitorForEvents(matching:motion) { [weak self] event in
            self?.checkPointer()
            return event
        }
        #endif
        timer = Timer.scheduledTimer(withTimeInterval: 0.1,repeats: true) { [weak self] _ in self?.tick() }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(sleepIndicator),name:NSWorkspace.willSleepNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wakeIndicator),name:NSWorkspace.didWakeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(screenChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        #if PERCH_SMOKE
        DispatchQueue.main.async {
            func capture(_ name:String) {
                let v = self.panel.contentView!
                let bitmap = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
                v.cacheDisplay(in:v.bounds,to:bitmap)
                try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/" + name + ".png"))
            }
            self.showWindows()
            precondition(self.panel.isVisible && self.setup == .invite)
            precondition(!self.panel.hasShadow && self.panel.contentView is NotchSurface)
            precondition(self.panel.frame.maxY == self.originScreen?.frame.maxY)
            precondition(NSApp.activationPolicy() == .accessory)
            precondition(self.reflection.ignoresMouseEvents && self.reflection.parent === self.panel)
            capture("setup")
            let lights = self.reflection.contentView!.layer!.sublayers!.first!
            let repLights = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(lights.bounds.width)*2,pixelsHigh:100,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            let context = NSGraphicsContext(bitmapImageRep:repLights)!.cgContext
            context.scaleBy(x:2,y:2)
            lights.render(in:context)
            try! repLights.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/reflection.png"))
            self.presentSetup(.checking,takeFocus:false)
            self.windowDidResignKey(Notification(name:NSWindow.didResignKeyNotification,object:self.panel))
            precondition(self.panel.isVisible && self.setup == .checking)
            capture("checking")
            self.isTrusted = true
            self.refreshSetup()
            precondition(self.setup == .ready && self.panel.isVisible)
            capture("ready")
            self.closePanel()
            precondition(!self.panel.isVisible && !self.reflection.isVisible)
            _ = self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false)
            precondition(self.setup == nil && self.panel.isVisible)
            self.closePanel()
            self.isTrusted = false
            _ = self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false)
            precondition(self.setup == .invite && self.panel.isVisible)
            print("Passed setup, Settings focus loss, grant, reopen with and without access")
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
        DispatchQueue.main.async { self.showWindows() }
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
        if isTrusted {
            closePanel()
            openAccessibility()
        } else {
            showWindows()
            continueSetup()
        }
    }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func showWindows() { show(false,fromEdge:false) }
    @objc func showDemo() { show(true,fromEdge:false) }
    @objc func closePanel() {
        setup = nil
        hoverGate.dismiss(inside: island(at:NSEvent.mouseLocation) != nil)
        cancelExit()
        tracking = false
        guard panel.isVisible, !closing else { return }
        #if PERCH_SMOKE
        finishClosing()
        #else
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let surface = panel.contentView as? NotchSurface else { finishClosing(); return }
        let work = DispatchWorkItem { [weak self] in self?.finishClosing() }
        foldWork = work
        panel.ignoresMouseEvents = true
        panel.resignKey()
        reflection.fadeOut()
        surface.fold()
        DispatchQueue.main.asyncAfter(deadline:.now()+ExitTiming.fold,execute:work)
        #endif
    }
    func windowDidResignKey(_ notification:Notification) {
        guard panel.isVisible, !closing, setup == nil, !choosingTerminal else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.choosingTerminal, self.panel.isVisible, !self.panel.isKeyWindow, self.setup == nil else { return }
            self.closePanel()
        }
    }
    func updateZones() {
        zones = NSScreen.screens.map { screen in
            (screen, HoverZone(frame:screen.frame,
                               left:screen.auxiliaryTopLeftArea?.maxX,
                               right:screen.auxiliaryTopRightArea?.minX,
                               inset:screen.safeAreaInsets.top))
        }
    }

    @objc func screenChanged() {
        hideIndicator()
        nextLightCheck = .distantPast
        updateZones()
        closePanel()
    }

    func island(at point: NSPoint) -> NSScreen? {
        if cameraLight.isVisible && cameraLight.frame.contains(point) {
            return cameraLight.screen
        }
        return zones.first { $0.1.contains(point) }?.0
    }

    func tick() {
        #if !PERCH_SMOKE
        updateIndicator()
        #endif
        if setup != nil {
            if Date() >= nextCheck {
                nextCheck = Date().addingTimeInterval(0.7)
                refreshSetup()
            }
        }
        if panel.isVisible && !closing && setup == nil && !demo && !choosingTerminal && Date().timeIntervalSince(lastActivity) > 1 {
            lastActivity = Date()
            refreshRows()
        }
        // Fallback when mouse events are coalesced or the pointer leaves the panel.
        checkPointer()
    }

    func checkPointer() {
        guard hover else { return }
        let point = NSEvent.mouseLocation
        let screen = island(at:point)
        let entered = hoverGate.sample(inside:screen != nil,
                                       dragging:NSEvent.pressedMouseButtons != 0)
        if setup != nil && setup != .ready { return }
        if entered && (!panel.isVisible || closing || setup == .ready || demo || originScreen != screen) {
            show(false,fromEdge:true,screen:screen)
            return
        }
        guard panel.isVisible, !closing, setup == nil, !choosingTerminal else { return }
        if panel.frame.insetBy(dx:-3,dy:-3).contains(point) {
            if !demo { tracking = true }
            cancelExit()
        } else if tracking {
            scheduleExit()
        }
    }

    func show(_ simulated:Bool,fromEdge:Bool,screen:NSScreen? = nil) {
        demo = simulated
        tracking = fromEdge
        cancelExit()
        originScreen = screen ?? NSScreen.screens.first(where: {$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main
        if !simulated && !isTrusted {
            presentSetup(setup == .checking ? .checking : .invite,takeFocus:true)
            return
        }
        setup = nil
        #if PERCH_SMOKE
        targets = []
        #else
        targets = simulated ? [] : Target.discover()
        #endif
        let previous = last
        func rank(_ t:Target) -> Int { previous.firstIndex(where:{ CFEqual($0,t.element) }) ?? Int.max }
        targets.sort { rank($0) < rank($1) }
        if !demo { last = targets.map(\.element) }
        rows = windowRows()
        if demo {
            rows = [Row(title:"Atlas",subtitle:"Running tests",state:"running"),Row(title:"Studio",subtitle:"The preview is ready.",request:"Approve the full render",state:"waiting",priority:3),Row(title:"Folio",subtitle:"Checking the layout",state:"running"),Row(title:"Beacon",subtitle:"Turn finished")]
        }
        if !demo { groupRows() }
        for i in rows.indices { rows[i].expanded = rows[i].request != nil }
        pages = Pages(rows.count)
        dividerSlots = AttentionLayout.breaks(rows.map { $0.priority })
        drawPanel()
        displayNotch()
    }
    func key(_ event:NSEvent) {
        guard !event.isARepeat, event.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty else { return }
        if setup != nil {
            if event.keyCode == 53 { closePanel() }
            if [36,76].contains(event.keyCode) { continueSetup() }
            return
        }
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
    @objc func terminals(_ button:NSButton) {
        let index = button.tag
        guard rows.indices.contains(index), let window = rows[index].workspace else { return }
        let choices = NSMenu()
        for (i,t) in window.terminals.enumerated() {
            let item = choices.addItem(withTitle:"\(i+1)   \(t.agent ?? "Terminal")   ·   \(t.description)",action:#selector(pickTerminal(_:)),keyEquivalent:"")
            item.target = self
            item.tag = index
            item.representedObject = t.id
        }
        let agents = window.terminals.enumerated().filter { $0.element.agent != nil }
        if !agents.isEmpty {
            choices.addItem(.separator())
            for (i,t) in agents {
                let resume = t.kind == "paused"
                let title = (resume ? "Resume alerts" : "Pause alerts") + " · T" + String(i+1) + " " + (t.agent ?? "")
                let action = choices.addItem(withTitle:title,action:#selector(togglePause(_:)),keyEquivalent:"")
                action.target = self
                action.tag = index
                action.representedObject = t.id
                action.toolTip = "Only changes Perch alerts for this terminal. The agent keeps running."
            }
        }
        choosingTerminal = true
        choices.popUp(positioning:nil,at:NSPoint(x:0,y:0),in:button)
        choosingTerminal = false
        if !closing && panel.isVisible { panel.makeKey() }
    }

    @objc func togglePause(_ item:NSMenuItem) {
        guard rows.indices.contains(item.tag), let id = item.representedObject as? String,
              let previous = rows[item.tag].workspace?.terminals.first(where: { $0.id == id }),
              let latest = BridgeCache.read().first(where:{ $0.token == rows[item.tag].workspace?.token }),
              let terminal = latest.terminals.first(where:{ $0.id == id && $0.pid == previous.pid }),
              TerminalPause.set(terminal,paused:previous.kind != "paused") else {
            self.item.button?.title = "Check terminal"
            DispatchQueue.main.asyncAfter(deadline:.now()+3) { [weak self] in self?.item.button?.title = "" }
            return
        }
        refreshRows()
    }

    @objc func pickTerminal(_ item:NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        select(item.tag, terminalID:id)
    }

    func groupRows() {
        let order = AttentionLayout.order(rows.map { $0.priority },finishes:rows.map { $0.finishedAt })
        precondition(rows.count == targets.count)
        targets = order.map { targets[$0] }
        rows = order.map { rows[$0] }
    }

    func windowRows() -> [Row] {
        let snapshots = LiveStatus.windows()
        let names = targets.map { $0.label.name }
        return targets.map { target in
            let label = target.label
            guard let w = WorkspaceInfo.match(label.name,among:names,snapshots:snapshots) else {
                return Row(title:label.name,subtitle:label.detail.isEmpty ? "No activity data" : label.detail)
            }
            let hint = Guidance(w)
            return Row(title:label.name,subtitle:hint.label,request:hint.action,state:w.displayState,
                       workspace:w,priority:hint.priority,finishedAt:hint.finishedAt)
        }
    }

    func refreshRows() {
        var next = windowRows()
        guard next.count == rows.count else { return }
        // Keep targets stationary while pointing, but always update status text.
        let freeze = panel.frame.contains(NSEvent.mouseLocation)
        for i in next.indices {
            next[i].expanded = freeze ? rows[i].expanded : next[i].request != nil
        }
        let changed = zip(rows,next).contains { a,b in
            a.finishedAt != b.finishedAt || a.expanded != b.expanded || a.subtitle != b.subtitle || a.request != b.request || a.state != b.state ||
            a.workspace?.terminals.map { $0.id } != b.workspace?.terminals.map { $0.id }
        }
        rows = next
        if changed { drawPanel() }
    }

    func select(_ idx:Int, terminalID:String? = nil) {
        guard !closing, rows.indices.contains(idx) else { return }
        let window = rows[idx].workspace
        let terminal = window?.terminals.first { $0.id == terminalID }

        closePanel()
        guard !demo,targets.indices.contains(idx) else { return }
        targets[idx].focus { [weak self] ok in
            if ok, let window, let terminal {
                if BridgeCache.reveal(terminal,in:window) { return }
                self?.item.button?.title = "Check terminal"
            } else if !ok {
                self?.item.button?.title = "Check window"
            } else { return }
            DispatchQueue.main.asyncAfter(deadline:.now()+3) { self?.item.button?.title = "" }
        }
    }
    @objc func back() { changePage(-1) }
    @objc func next() { changePage(1) }
    func changePage(_ step:Int) { pages.move(step);drawPanel() }

    func drawPanel() {
        guard let screen = originScreen else { return }
        let width:CGFloat = min(488,screen.frame.width-40)
        let top = max(30,screen.safeAreaInsets.top)
        let visible = (1...9).compactMap { pages.target($0) }
        let priorities = visible.map { rows[$0].priority }
        let boundaries = AttentionLayout.breaks(priorities)
        let gaps = visible.dropFirst().filter { dividerSlots.contains($0) }.count
        let side:CGFloat = 16
        let headerPadding:CGFloat = 9
        let footerPadding:CGFloat = 17
        let sectionGap:CGFloat = 18
        let footer:CGFloat = (demo || pages.total > 1) ? 32 : 0
        let fixed = top + headerPadding + footerPadding + CGFloat(gaps)*sectionGap + footer
        let natural = visible.reduce(CGFloat.zero) { $0 + (rows[$1].expanded ? 70 : 48) }
        let scale = min(1, (screen.frame.height-fixed-12)/max(1,natural))
        let heights: [CGFloat] = visible.map { floor((rows[$0].expanded ? 70 : 48)*scale) }
        let height = fixed + heights.reduce(0,+) + (rows.isEmpty ? 76 : 0)
        let view = NSView(frame:NSRect(x:0,y:0,width:width,height:height))
        let gray = NSColor(calibratedWhite:0.72,alpha:1)
        let amber = StatusCue.gold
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
        let primary = Guidance.next(visible.map { rows[$0].priority },finishes:visible.map { rows[$0].finishedAt })
        let attention = rows.filter { $0.priority > 0 }.count
        let live = rows.filter { ["running","active","loop"].contains($0.state) || $0.workspace?.inLoop == true }.count
        let wing = screen.auxiliaryTopLeftArea.map { $0.maxX - (screen.frame.midX-width/2) } ?? width/2
        if !demo && !rows.isEmpty && wing >= 118 {
            if attention > 0 {
                label(attention == 1 ? "1 needs you" : "\(attention) need you",28,height-top/2-3,90,11.5,AttentionBand.action,true)
            } else {
                label("Perch",28,height-top/2-3,65,11.5,gray,true)
            }
            if live > 0 { label("\(live) active",width-83,height-top/2-3,66,11.5,StatusCue.mint,true) }
        }
        var y = height-top-headerPadding
        if rows.isEmpty {
            label("No VS Code windows found",18,y-16,width-32,14,.white,true)
            label("Open a VS Code window, then try again.",18,y-44,width-30,12,gray)
        }
        let rects: [NSRect] = visible.enumerated().map { slot, i in
            let gap:CGFloat = slot > 0 && dividerSlots.contains(i) ? sectionGap : 0
            let h = heights[slot]
            y -= h + gap
            return NSRect(x:side,y:y,width:width-2*side,height:h)
        }
        AttentionBand.place(in:view,rects:rects,priorities:priorities,primary:primary)
        for (slot,i) in visible.enumerated() {
            let rect = rects[slot]
            let row = rows[i]
            if slot > 0 && boundaries.contains(slot) {
                let edge = (rects[slot-1].minY + rect.maxY) / 2
                let line = NSView(frame:NSRect(x:30,y:edge,width:width-60,height:1/max(1,screen.backingScaleFactor)))
                line.wantsLayer = true
                line.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.16).cgColor
                view.addSubview(line)
            }
            let mid = rect.midY
            let count = row.workspace?.terminals.count ?? 0
            let state = row.state
            let isNext = primary == slot
            view.addSubview(StatusCue(state,mid:mid,primary:isNext))
            let statusColor:NSColor
            switch state {
            case "loop": statusColor = StatusCue.mint
            case "running","active": statusColor = StatusCue.blue
            default: statusColor = gray
            }
            let detailWidth = width - (count > 0 ? 300 : 244)
            label(row.title,53,mid,132,12.5,.white,true)
            if let request = row.request {
                label(request,193,mid+(row.expanded ? 10:0),detailWidth,12.5,isNext ? AttentionBand.action : .white,true)
                if row.expanded { label(row.subtitle,193,mid-11,detailWidth,11.5,AttentionBand.detail) }
            } else {
                label(row.subtitle,193,mid,detailWidth,12,statusColor)
            }
            let cap = NSView(frame:NSRect(x:width-52,y:mid-11,width:22,height:22))
            cap.wantsLayer = true
            cap.layer?.cornerRadius = 5
            cap.layer?.backgroundColor = isNext ? amber.withAlphaComponent(0.135).cgColor : NSColor.white.withAlphaComponent(0.075).cgColor
            if isNext {
                cap.layer?.borderColor = amber.withAlphaComponent(0.22).cgColor
                cap.layer?.borderWidth = 1 / max(1,screen.backingScaleFactor)
            }
            view.addSubview(cap)
            label(String(slot+1),width-47,mid-1,18,11.5,isNext ? amber:gray,true)
            let b = button("",rect,#selector(clicked(_:)))
            b.tag=i
            if count > 0 {
                let countButton = button("", NSRect(x:width-111,y:mid-15,width:51,height:30),#selector(terminals(_:)))
                countButton.tag = i
                countButton.attributedTitle = NSAttributedString(string:"\(count)  ⌄",attributes:[.foregroundColor:gray,.font:NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium)])
                countButton.toolTip = "Show terminals"
                countButton.setAccessibilityLabel("Show \(count) terminals for \(row.title)")
            }
            b.toolTip = isNext ? "Press \(slot+1) to open \(row.title)" : [row.title,row.subtitle].joined(separator:" — ")
            b.setAccessibilityLabel("\(slot+1) \(row.title) \(row.request ?? "") \(row.subtitle)")
        }
        if demo { label("Simulated activity   ·   Esc to close",20,20,width-40,12,amber) }
        if pages.total>1 {
            _ = button("‹",NSRect(x:12,y:6,width:30,height:28),#selector(back))
            label("\(pages.index+1) / \(pages.total)",50,20,98,12,gray)
            _ = button("›",NSRect(x:136,y:6,width:30,height:28),#selector(next))
        }
        mount(view,on:screen)
    }
}

let app = NSApplication.shared
let delegate = Perch()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
