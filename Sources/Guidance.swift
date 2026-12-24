import Foundation

struct Guidance {
    let label: String
    let action: String?
    let priority: Int
    var finishedAt: Double = 0

    static func age(_ timestamp: Double?, now: Double) -> String? {
        guard let stamp = timestamp, stamp.isFinite, stamp > 0, stamp <= now else { return nil }
        let seconds = (now-stamp)/1000
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(Int(seconds/60))m ago" }
        if seconds < 86400 { return "\(Int(seconds/3600))h ago" }
        return "\(Int(seconds/86400))d ago"
    }

    init(_ w:WorkspaceInfo, now:Double = BridgeCache.now) {
        let agents = w.terminals.filter { $0.agent != nil && !["paused","aged"].contains($0.kind) }
        let lead = w.lead
        let latest = Self.age(agents.compactMap(\.observedAt).max(),now:now)
        let agent = agents.count == 1 ? agents.first?.agent ?? "Agent" : "Agents"
        let state = w.displayState
        let waiting = w.terminals.indices.filter { ["waiting","input","approval"].contains(w.terminals[$0].kind) }
        let note = w.inLoop == true ? "In loop" : w.terminals.contains(where:{ ["active","running"].contains($0.kind) }) ? "Work continues" : nil
        switch state {
        case "input","waiting","approval":
            let n = waiting.map { String($0+1) }.joined(separator:", ")
            let location = (waiting.count > 1 ? "Terminals " : "Terminal ") + n
            label = note.map { location + " · " + $0 } ?? location
            action = state == "input" ? "Answer the question" : state == "approval" ? "Check request" : "Review permission"
            priority = state == "approval" ? 2 : 3
        case "followUp":
            let completion = agents.filter { ["stopped","done"].contains($0.kind) }
                .max { ($0.observedAt ?? 0) < ($1.observedAt ?? 0) }
            let stopped = completion?.kind == "stopped"
            let done = completion?.kind == "done"
            finishedAt = completion?.observedAt ?? 0
            let when = Self.age(completion?.observedAt,now:now)
            let slot = w.terminals.firstIndex { $0.id == completion?.id }
            let suffix = w.terminals.filter({ $0.agent != nil }).count > 1 && slot != nil ? " · T" + String((slot ?? 0)+1) : ""
            let reason = stopped ? "Stopped" : done ? "Finished" : "Idle"
            if !done && !stopped, let latest, latest.hasSuffix(" ago") {
                label = "Idle for " + latest.dropLast(4)
            } else {
                label = (when.map { reason + " " + $0 } ?? reason) + suffix
            }
            action = stopped ? "Check the session" : done ? "Review the result" : agents.count == 1 ? "Give \(agent) a task" : "Choose the next task"
            priority = 1
        case "paused","aged":
            priority = 0
            action = nil
            let quiet = w.terminals.filter { ["paused","aged"].contains($0.kind) }
            if quiet.count > 1 && state == "paused" { label = w.summary }
            else if state == "paused" { label = "Paused" }
            else if let age = Self.age(quiet.compactMap(\.observedAt).max(),now:now), age.hasSuffix(" ago") {
                label = "Idle for " + age.dropLast(4)
            } else { label = "Idle" }
        case "running":
            priority = 0
            action = nil
            if !w.terminals.contains(where: { ["paused","aged"].contains($0.kind) }), agents.count == 1, let t = agents.first, t.kind == "running", let stamp = t.observedAt,
               stamp <= now, now-stamp >= 60000 {
                let minutes = Int((now-stamp)/60000)
                label = "Working · " + (minutes < 60 ? "\(minutes)m" : "\(minutes/60)h \(minutes%60)m")
            } else { label = w.summary }
        case "loop":
            priority = 0
            action = nil
            label = w.loopCycle.map { "In loop · Cycle \($0)" } ?? "In loop"
        case "between":
            priority = 0
            action = nil
            label = "Loop open · No worker"
        case "open","quiet","unknown":
            priority = 0
            action = nil
            label = latest.map { "Last output " + $0 } ?? (agents.isEmpty ? w.summary : "Activity unknown")
        default:
            priority = 0
            action = nil
            if state == "active" && agents.count == 1 { label = "\(agent) · Recent output" }
            else if state == "error" { label = lead?.description ?? w.summary }
            else { label = w.summary }
        }
    }

    static func next(_ priorities:[Int], finishes:[Double] = []) -> Int? {
        guard let best = priorities.max(), best > 0 else { return nil }
        guard best == 1, finishes.count == priorities.count else { return priorities.firstIndex(of:best) }
        return priorities.indices.filter { priorities[$0] == best }.max { finishes[$0] < finishes[$1] }
    }
}

enum AttentionLayout {
    // Use this permutation for both rows and targets, once per opening.
    static func order(_ priorities:[Int], finishes:[Double]) -> [Int] {
        priorities.indices.sorted { i,j in
            if priorities[i] != priorities[j] { return priorities[i] > priorities[j] }
            if priorities[i] == 1 && finishes.count == priorities.count && finishes[i] != finishes[j] {
                return finishes[i] > finishes[j]
            }
            return i < j
        }
    }

    static func breaks(_ priorities:[Int]) -> Set<Int> {
        Set(priorities.indices.dropFirst().filter { i in
            (priorities[i-1] > 0) != (priorities[i] > 0)
        })
    }

    static func pending(_ windows:[WorkspaceInfo]) -> Bool {
        windows.contains { Guidance($0).priority > 0 }
    }
}
