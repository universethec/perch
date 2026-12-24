import Foundation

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
