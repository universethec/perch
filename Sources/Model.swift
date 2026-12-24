import Foundation
import CoreGraphics

struct Pages {
    let count: Int
    private(set) var index = 0
    var total: Int { max(1, (count+8)/9) }
    init(_ count: Int) { self.count = max(count,0) }
    mutating func move(_ step: Int) { index = min(total-1,max(0,index+step)) }
    func target(_ digit: Int) -> Int? {
        guard (1...9).contains(digit) else { return nil }
        let i = index*9+digit-1
        return i < count ? i : nil
    }
}

struct Label {
    let name: String
    let detail: String
    init(_ title: String) {
        var parts = title.components(separatedBy: " — ")
        if parts.last == "Visual Studio Code" { parts.removeLast() }
        let last = parts.popLast() ?? ""
        name = last.isEmpty ? "VS Code" : last
        detail = parts.joined(separator: " — ")
    }
}

struct HoverZone {
    let frame: CGRect
    let left: CGFloat?
    let right: CGFloat?
    let inset: CGFloat

    func contains(_ point: CGPoint) -> Bool {
        // CGRect.contains excludes maxY, precisely where the pointer stops.
        let minX = left ?? frame.midX - 88
        let maxX = right ?? frame.midX + 88
        return point.x >= minX && point.x <= maxX &&
            point.y <= frame.maxY && point.y >= frame.maxY - max(8, inset)
    }
}

struct HoverGate {
    private var wasInside = false

    mutating func sample(inside: Bool, dragging: Bool) -> Bool {
        defer { wasInside = inside }
        return inside && !wasInside && !dragging
    }

    mutating func dismiss(inside: Bool) {
        // An intentional dismissal lasts only until the next fresh entry.
        wasInside = inside
    }
}

enum ExitTiming {
    static let grace: TimeInterval = 0.06
    static let fold: TimeInterval = 0.14
}

struct ShortcutEdge {
    private var held = false
    mutating func pressed(_ down:Bool) -> Bool {
        defer { held = down }
        return down && !held
    }

    static func shouldClose(visible:Bool, folding:Bool) -> Bool {
        visible && !folding
    }
}
