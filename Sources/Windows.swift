import AppKit
import ApplicationServices

func attr(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element,key as CFString,&value) == .success else { return nil }
    return value
}

struct Target {
    let owner: NSRunningApplication
    let element: AXUIElement
    let label: Label

    static func discover() -> [Target] {
        guard AXIsProcessTrusted() else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier: "com.microsoft.VSCode").flatMap { app -> [Target] in
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root,0.35)
            let windows = attr(root,kAXWindowsAttribute) as? [AXUIElement] ?? []
            return windows.compactMap { window in
                guard attr(window,kAXSubroleAttribute) as? String == kAXStandardWindowSubrole else { return nil }
                return Target(owner: app,element: window,label: Label(attr(window,kAXTitleAttribute) as? String ?? ""))
            }
        }
    }

    func focus(_ finished: @escaping (Bool) -> Void) {
        guard !owner.isTerminated, attr(element,kAXRoleAttribute) as? String == kAXWindowRole else { finished(false); return }
        if attr(element,kAXMinimizedAttribute) as? Bool == true {
            guard AXUIElementSetAttributeValue(element,kAXMinimizedAttribute as CFString,kCFBooleanFalse) == .success else { finished(false); return }
        }
        owner.unhide()
        owner.activate()
        AXUIElementSetAttributeValue(element,kAXMainAttribute as CFString,kCFBooleanTrue)
        AXUIElementPerformAction(element,kAXRaiseAction as CFString)
        DispatchQueue.main.asyncAfter(deadline: .now()+0.55) {
            let root = AXUIElementCreateApplication(owner.processIdentifier)
            guard self.owner.isActive,let active = attr(root,kAXFocusedWindowAttribute) else { finished(false); return }
            finished(CFEqual(active,self.element))
        }
    }
}
