import Foundation
import Darwin

struct TerminalInfo: Codable {
    let id: String
    let pid: Int32
    let state: String
    var agent: String? = nil
    var status: String? = nil

    var observedAt: Double? = nil

    var kind: String { status ?? state }
    var priority: Int {
        switch kind {
        case "waiting","input": return 5
        case "approval": return 4
        case "running","active": return 3
        case "error": return 2
        case "done","stopped","open","idle","aged","paused": return 1
        default: return 0
        }
    }
    var description: String {
        switch kind {
        case "waiting": return "Permission needed"
        case "approval": return "Approval requested"
        case "running": return agent == nil ? "Command running" : "Working"
        case "error": return "Command failed"
        case "done": return agent == nil ? "Command finished" : "Turn finished"
        case "stopped": return "Stopped"
        case "open": return "Open"
        case "idle","aged": return "Idle"
        case "paused": return "Paused"
        case "active": return "Active"
        case "input": return "Waiting for input"
        case "shell": return "Shell idle"
        case "utility": return "Keep awake"
        case "sleep": return "Sleeping"
        case "quiet": return agent == nil ? "Shell open" : "Open"
        default: return "Status unavailable"
        }
    }
}

struct WorkspaceInfo: Codable {
    let token:String
    let name:String
    let updated:Double
    var terminals:[TerminalInfo]

    // A worker belongs to the project, never invent a terminal for it.
    var inLoop: Bool? = nil
    var loopCycle: Int? = nil
    var coordinatorOpen: Bool? = nil
    var needsFollowUp: Bool {
        guard inLoop != true, coordinatorOpen != true, !terminals.contains(where:{ ["running","active","waiting","input","approval"].contains($0.kind) }) else { return false }
        let agents = terminals.filter { $0.agent != nil }
        return agents.contains { ["done","stopped","idle"].contains($0.kind) }
    }
    var displayState: String {
        if let lead, ["waiting","input","approval"].contains(lead.kind) { return lead.kind }
        if inLoop == true { return "loop" }
        if coordinatorOpen == true && !["running","active","error"].contains(lead?.kind ?? "") { return "between" }
        if needsFollowUp { return "followUp" }
        let relevant = terminals.filter { !["shell","utility","sleep"].contains($0.kind) }
        if !relevant.isEmpty && relevant.allSatisfy({ ["aged","paused"].contains($0.kind) }) {
            return relevant.contains(where: { $0.kind == "paused" }) ? "paused" : "aged"
        }
        if let live = relevant.first(where: { !["aged","paused"].contains($0.kind) }),
           ["aged","paused"].contains(lead?.kind ?? "") { return live.kind }
        return lead?.kind ?? "unknown"
    }
    var lead:TerminalInfo? { terminals.max { $0.priority < $1.priority } }
    var summary:String {
        let agents = terminals.filter { $0.agent != nil }
        let visible = terminals.filter { !["utility","sleep","shell"].contains($0.kind) }
        guard let first = lead else { return "No terminals" }
        let working = visible.filter { $0.kind=="running" && $0.agent != nil }.count
        let commands = visible.filter { $0.kind=="running" && $0.agent == nil }.count
        let active = agents.filter { $0.kind=="active" }.count
        let waiting = agents.filter { ["waiting","input"].contains($0.kind) }.count
        let requests = agents.filter { $0.kind=="approval" }.count
        let finished = agents.filter { ["done","stopped"].contains($0.kind) }.count
        let paused = visible.filter { $0.kind == "paused" }.count
        let aged = visible.filter { $0.kind == "aged" }.count
        let opened = agents.filter { ["open","idle","quiet"].contains($0.kind) }.count
        if inLoop == true {
            if waiting > 0 { return "In loop · \(waiting) waiting" }
            if requests > 0 { return "In loop · Request" }
            return "In loop"
        }
        if visible.count <= 1 {
            let item = visible.first ?? first
            return item.agent.map { $0 + " · " + item.description } ?? item.description
        }
        let busy = working + active
        let liveLabel = active > 0 ? "active" : "working"
        let failed = visible.filter { $0.kind=="error" }.count
        var counts:[String] = []
        if busy > 0 { counts.append("\(busy) \(liveLabel)") }
        if waiting > 0 { counts.append("\(waiting) waiting") }
        if requests > 0 { counts.append(requests == 1 ? "1 request" : "\(requests) requests") }
        if failed > 0 { counts.append("\(failed) failed") }
        if commands > 0 { counts.append(commands == 1 ? "1 command" : "\(commands) commands") }
        if finished > 0 { counts.append("\(finished) finished") }
        if paused > 0 { counts.append("\(paused) paused") }
        if aged > 0 { counts.append("\(aged) idle") }
        if opened == agents.count && counts.isEmpty && opened > 1 { return "\(opened) agents open" }
        if opened > 0 { counts.append("\(opened) open") }
        if !counts.isEmpty { return counts.prefix(2).joined(separator:" · ") }
        return first.description
    }

    static func match(_ title: String, among names: [String], snapshots: [WorkspaceInfo]) -> WorkspaceInfo? {
        guard !title.isEmpty, names.filter({ $0 == title }).count == 1 else { return nil }
        let candidates = snapshots.filter { $0.name == title }
        return candidates.count == 1 ? candidates.first : nil
    }
}

enum BridgeCache {
    #if PERCH_EVENT_TEST
    static let directory = URL(fileURLWithPath:ProcessInfo.processInfo.environment["PERCH_TEST_DIR"]!)
    #else
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/com.universethec.perch")
    #endif
    static var now:Double { Date().timeIntervalSince1970*1000 }

    static func read() -> [WorkspaceInfo] {
        let urls = (try? FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)) ?? []
        return urls.compactMap { url -> WorkspaceInfo? in
            guard url.pathExtension == "json",
                  UUID(uuidString:url.deletingPathExtension().lastPathComponent) != nil,
                  let data = try? Data(contentsOf:url), data.count < 262144,
                  var w = try? JSONDecoder().decode(WorkspaceInfo.self,from:data),
                  url.lastPathComponent == w.token+".json", abs(now-w.updated) < 13000,
                  w.terminals.allSatisfy({UUID(uuidString:$0.id) != nil}) else { return nil }
            for i in w.terminals.indices {
                let t = w.terminals[i]
                let eventURL = directory.appendingPathComponent(t.id+".signal")
                guard let payload = try? Data(contentsOf:eventURL), payload.count < 1024,
                      let event = try? JSONDecoder().decode(AgentSignal.self,from:payload),
                      event.pid == t.pid, event.birth == birth(t.pid),
                      ["Claude","Codex"].contains(event.agent), now >= event.time,
                      now-event.time < TerminalInfo.idleAfter else { continue }
                w.terminals[i].observedAt = event.time
                w.terminals[i].agent = event.agent
                w.terminals[i].status = now-event.time > 120000 && ["approval","running","waiting"].contains(event.status) ? "quiet" : event.status
            }
            return w
        }
    }

    static func birth(_ pid:Int32) -> UInt64? {
        guard pid > 0 else { return nil }
        var info = proc_bsdinfo()
        let n = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&info,n) == n else { return nil }
        return info.pbi_start_tvsec*1000000+info.pbi_start_tvusec
    }

    static func reveal(_ terminal: TerminalInfo, in workspace: WorkspaceInfo) -> Bool {
        guard let latest = read().first(where: { $0.token == workspace.token }),
              latest.terminals.contains(where: { $0.id == terminal.id && $0.pid == terminal.pid }),
              let data = try? JSONSerialization.data(withJSONObject:["id":terminal.id,"time":now]) else { return false }
        do {
            try data.write(to:directory.appendingPathComponent(latest.token+".select"),options:.atomic)
            return true
        } catch { return false }
    }
}

struct AgentSignal:Codable {
    let agent:String
    let pid:Int32
    let birth:UInt64
    let time:Double
    let status:String
}

// Snoozing is local to this terminal instance, never its position in the window.
struct TerminalPause: Codable {
    let pid: Int32
    let birth: UInt64
    let time: Double

    static func url(_ terminal: TerminalInfo) -> URL? {
        guard UUID(uuidString:terminal.id) != nil else { return nil }
        return BridgeCache.directory.appendingPathComponent(terminal.id + ".pause")
    }

    static func load(_ terminal: TerminalInfo) -> Double? {
        guard let file = url(terminal), let data = try? Data(contentsOf:file), data.count < 512,
              let mark = try? JSONDecoder().decode(Self.self,from:data),
              mark.time > 0, mark.pid == terminal.pid, mark.birth == BridgeCache.birth(terminal.pid)
        else { return nil }
        return mark.time
    }

    static func set(_ terminal: TerminalInfo, paused: Bool) -> Bool {
        guard let file = url(terminal), let birth = BridgeCache.birth(terminal.pid) else { return false }
        let mark = Self(pid:terminal.pid,birth:birth,time:paused ? BridgeCache.now : 0)
        do {
            try JSONEncoder().encode(mark).write(to:file,options:.atomic)
            return true
        } catch { return false }
    }
}

extension TerminalInfo {
    static let idleAfter: Double = 3 * 60 * 60 * 1000

    func presented(now:Double,pause:Double?) -> Self {
        var item = self
        if let pause, pause > 0, pause <= now, now - pause < Self.idleAfter {
            item.status = "paused"
            item.observedAt = pause
        } else if let stamp = observedAt, stamp > 0, now - stamp >= Self.idleAfter,
                  ["idle","done","stopped","open","quiet","waiting","input","approval","error"].contains(kind) {
            item.status = "aged"
        }
        return item
    }
}
