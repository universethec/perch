import AppKit
import Carbon.HIToolbox

// Register only the chosen combination. No global keyboard event monitor.
final class Shortcut {
    enum Choice: Int, CaseIterable {
        case controlComma = 5, controlOption = 0, control = 1, off = 2, command = 3, commandPeriod = 4

        var title: String {
            switch self {
            case .controlComma: return "Control + ,"
            case .controlOption: return "Control + Option + `"
            case .control: return "Control + `   (overrides VS Code terminal)"
            case .command: return "Command + `   (macOS window cycling)"
            case .commandPeriod: return "Command + .   (overrides Quick Fix)"
            case .off: return "Off"
            }
        }
        var code: UInt32 {
            switch self {
            case .controlComma: return UInt32(kVK_ANSI_Comma)
            case .commandPeriod: return UInt32(kVK_ANSI_Period)
            default: return UInt32(kVK_ANSI_Grave)
            }
        }

        static func preferred(_ stored: Int?) -> Choice {
            stored.flatMap(Choice.init(rawValue:)) ?? .controlComma
        }

        var flags: UInt32 {
            switch self {
            case .controlOption: return UInt32(controlKey | optionKey)
            case .control, .controlComma: return UInt32(controlKey)
            case .command, .commandPeriod: return UInt32(cmdKey)
            case .off: return 0
            }
        }
    }

    private var edge = ShortcutEdge()
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private(set) var choice: Choice = .off
    var callback: (() -> Void)?

    init() {
        let specs = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard result == noErr, key.signature == 0x50524348, key.id == 1 else {
                return OSStatus(eventNotHandledErr)
            }
            let shortcut = Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue()
            if shortcut.edge.pressed(GetEventKind(event) == UInt32(kEventHotKeyPressed)) {
                shortcut.callback?()
            }
            return noErr
        }, specs.count, specs, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult
    func set(_ next: Choice) -> Bool {
        guard choice != next else { return true }
        var newRef: EventHotKeyRef?
        if next != .off {
            guard handler != nil else { return false }
            let key = EventHotKeyID(signature:0x50524348,id:1)
            guard RegisterEventHotKey(next.code,next.flags,key,
                                      GetApplicationEventTarget(),0,&newRef) == noErr else { return false }
        }
        if let reference { UnregisterEventHotKey(reference) }
        edge = ShortcutEdge()
        reference = newRef
        choice = next
        return true
    }

    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}

extension Perch {
    func configureShortcut() {
        let entry = NSMenuItem(title:"Keyboard shortcut",action:nil,keyEquivalent:"")
        let choices = NSMenu()
        entry.submenu = choices
        menu.addItem(entry)
        for option in Shortcut.Choice.allCases {
            let item = choices.addItem(withTitle:option.title,action:#selector(setShortcut(_:)),keyEquivalent:"")
            item.tag = option.rawValue
            item.target = self
        }
        shortcut.callback = { [weak self] in
            guard let self, !self.choosingTerminal else { return }
            if ShortcutEdge.shouldClose(visible:self.panel.isVisible,folding:self.closing) {
                self.closePanel()
            } else {
                self.showWindows()
            }
        }
        let stored = UserDefaults.standard.object(forKey:"perchShortcut") as? Int
        let ok = shortcut.set(Shortcut.Choice.preferred(stored))
        updateShortcutMenu(choices,ok)
    }

    @objc func setShortcut(_ entry:NSMenuItem) {
        guard let choice = Shortcut.Choice(rawValue:entry.tag), let choices = entry.menu else { return }
        let ok = shortcut.set(choice)
        if ok { UserDefaults.standard.set(choice.rawValue,forKey:"perchShortcut") }
        updateShortcutMenu(choices,ok)
    }

    private func updateShortcutMenu(_ menu:NSMenu,_ ok:Bool) {
        for entry in menu.items {
            entry.state = entry.tag == shortcut.choice.rawValue ? .on : .off
        }
        menu.supermenu?.items.first(where: { $0.submenu === menu })?.title =
            ok ? "Keyboard shortcut" : "Keyboard shortcut · choice unavailable"
    }
}
