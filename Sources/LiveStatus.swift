import Foundation
import Darwin

// A foreground program establishes identity, not activity. Only use recent,
// process-specific signals. Never open a rollout, shell history or terminal buffer.
enum LiveStatus {
    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private static let tui = home.appendingPathComponent(".codex/log/tui")
    private static let marker = try! NSRegularExpression(
        pattern: #"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z +(?:TRACE +push_delta|DEBUG +ConsolidateAgentMessage|(?:INFO|DEBUG) +TurnDiffEvent):"#)

    static func codexMarker(_ line:String) -> Bool {
        marker.firstMatch(in:line,range:NSRange(line.startIndex...,in:line)) != nil
    }

    private static func process(_ pid:Int32) -> proc_bsdinfo? {
        guard pid > 1 else { return nil }
        var info = proc_bsdinfo()
        let n = Int32(MemoryLayout.size(ofValue:info))
        guard proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&info,n) == n,
              info.pbi_uid == getuid() else { return nil }
        return info
    }

    // Only regular user-owned files with a bounded read. No diagnostic text
    // is persisted. Keep the token, completion and input streams separate.
    private static func read(_ url:URL, limit:Int, tail:Bool) -> Data? {
        let fd = open(url.path,O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var s = stat()
        guard fstat(fd,&s)==0, s.st_uid == getuid(), (s.st_mode & S_IFMT) == S_IFREG,
              s.st_size > 0, tail || s.st_size <= limit else { return nil }

        let count = min(limit,Int(s.st_size))
        var bytes = Data(count:count)
        let n = bytes.withUnsafeMutableBytes { pread(fd,$0.baseAddress,count,s.st_size-Int64(count)) }
        guard n == count else { return nil }
        if s.st_size > count, let newline = bytes.firstIndex(of:10) { return Data(bytes.suffix(from:newline+1)) }
        return bytes
    }

    private static func codexOutput(_ pid:Int32) -> Double? {
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating:proc_fdinfo(),count:512)
        let n = Int(proc_pidinfo(pid,PROC_PIDLISTFDS,0,&fds,Int32(stride*fds.count)))/stride
        guard n > 0 else { return nil }
        let now = Date()
        for fd in fds.prefix(n) where fd.proc_fdtype == PROX_FDTYPE_VNODE {
            var node = vnode_fdinfowithpath()
            let size = Int32(MemoryLayout.size(ofValue:node))
            guard proc_pidfdinfo(pid,fd.proc_fd,PROC_PIDFDVNODEPATHINFO,&node,size) == size else { continue }
            let path = withUnsafeBytes(of:node.pvip.vip_path) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
            guard path.hasSuffix(".log"), path.hasPrefix(tui.path+"/") else { continue }
            let url = URL(fileURLWithPath:path)
            guard url.deletingLastPathComponent().path == tui.path,
                  UUID(uuidString:String(url.lastPathComponent.prefix(36))) != nil,
                  let bytes = read(url,limit:8192,tail:true) else { continue }
            for line in bytes.split(separator:10).reversed() {
                let prefix = String(decoding:line.prefix(68),as:UTF8.self)
                guard codexMarker(prefix), let stamp = prefix.split(separator:" ").first else { continue }
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
                guard let date = formatter.date(from:String(stamp)) ?? ISO8601DateFormatter().date(from:String(stamp)) else { continue }
                guard date <= now else { continue }
                return date.timeIntervalSince1970 * 1000
            }
        }
        return nil
    }

    private struct ClaudeSession: Decodable {
        let pid: Int32
        let status: String
        let startedAt: Double
        let statusUpdatedAt: Double?
    }

    private static func claudeStatus(_ pid:Int32, _ start:UInt64, observed:inout Double?) -> String? {
        let url = home.appendingPathComponent(".claude/sessions/").appendingPathComponent(String(pid)+".json")
        guard let data = read(url,limit:65536,tail:false),
              let state = try? JSONDecoder().decode(ClaudeSession.self,from:data),
              state.pid == pid, abs(state.startedAt/1000 - Double(start)) < 60 else { return nil }
        observed = state.statusUpdatedAt
        switch state.status {
        case "idle": return "idle"
        case "working","running","busy": return "running"
        case "waiting_for_permission","waiting_for_input": return "input"
        default: return nil
        }
    }

    static func resolve(_ entry:TerminalInfo) -> TerminalInfo {
        guard let shell = process(entry.pid) else { return entry }
        let pid = Int32(bitPattern:shell.e_tpgid)
        guard let current = process(pid) else { return entry }
        var t = entry
        let name = withUnsafeBytes(of:current.pbi_name) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
        if ["caffeinate","sleep"].contains(name) {
            t.agent = nil
            t.status = name == "caffeinate" ? "utility" : "sleep"
            return t
        }
        if pid == t.pid && ["bash","zsh","fish","sh","nu"].contains(name) {
            t.agent = nil
            t.status = ["error","done"].contains(t.state) ? t.state : "shell"
            return t
        }
        if name == "codex" || name == "claude" { t.agent = name == "codex" ? "Codex" : "Claude" }
        guard let agent = t.agent else { return t }
        if ["waiting","approval","running"].contains(t.kind) { return t }
        if agent == "Codex", name == "codex", let stamp = codexOutput(pid) {
            if !["done","stopped"].contains(t.kind) { t.observedAt = stamp }
            if BridgeCache.now - stamp < 8000 {
                if !["done","stopped"].contains(t.kind) { t.status = "active" }
            }
        } else if agent == "Claude", let status = claudeStatus(pid,current.pbi_start_tvsec,observed:&t.observedAt) {
            t.status = status
        }
        if ["quiet","unknown"].contains(t.kind) { t.status = "open" }
        return t
    }

    static func windows() -> [WorkspaceInfo] {
        let snapshots = BridgeCache.read()
        let loops = LoopActivity.active(in:snapshots)
        let turns = CodexTurns()?.statuses(snapshots) ?? [:]
        return snapshots.map { workspace in
            var w = workspace
            w.loopCycle = loops.cycles[w.token]
            w.inLoop = w.loopCycle != nil
            w.coordinatorOpen = loops.coordinators.contains(w.token)
            w.terminals = w.terminals.map { entry in
                guard let turn = turns[entry.id] else { return resolve(entry) }
                var terminal = entry
                // An actual approval request takes precedence over its running turn.
                // Discard the request when that turn ends or a newer turn starts.
                if ["waiting","input","approval"].contains(entry.kind),
                   turn.kind == "running", (entry.observedAt ?? 0) >= turn.time {
                    return terminal
                }
                if entry.kind == "running", turn.kind != "running",
                   (entry.observedAt ?? 0) >= turn.time + 1000 { return terminal }
                terminal.status = turn.kind
                terminal.observedAt = turn.time
                return terminal
            }
            let now = BridgeCache.now
            w.terminals = w.terminals.map { t in
                t.presented(now:now,pause:TerminalPause.load(t))
            }
            return w
        }
    }
}


// Loop Kit redirects each live worker's stdout into the file named in
// latest-worker.logpath. A lingering file or a tmux pane alone proves nothing.
enum LoopActivity {
    static func workerMatches(name: String, output: String, expected: String, writable: Bool) -> Bool {
        guard writable, output == expected,
              ["codex","claude"].contains(name) else { return false }
        let file = (output as NSString).lastPathComponent
        return file.range(of:"^worker-" + name + "-[0-9]+-try[0-9]+[.][a-zA-Z0-9]+$",options:.regularExpression) != nil
    }

    private static func root(_ pid:Int32, name:String) -> URL? {
        guard pid > 1, !name.isEmpty else { return nil }
        var dir = proc_vnodepathinfo()
        let bytes = Int32(MemoryLayout.size(ofValue:dir))
        guard proc_pidinfo(pid,PROC_PIDVNODEPATHINFO,0,&dir,bytes)==bytes else { return nil }
        let path = withUnsafeBytes(of:dir.pvi_cdir.vip_path) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
        guard path.hasPrefix("/") else { return nil }
        var folder = URL(fileURLWithPath:path,isDirectory:true)
        while folder.path != "/" {
            if folder.lastPathComponent == name { return folder }
            folder.deleteLastPathComponent()
        }
        return nil
    }

    private static func currentOutput(_ root:URL) -> String? {
        let state = root.appendingPathComponent("loop/state",isDirectory:true)
        let marker = state.appendingPathComponent("latest-worker.logpath")
        let fd = open(marker.path,O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd,&info)==0, info.st_uid==getuid(), (info.st_mode & S_IFMT)==S_IFREG,
              (1...4096).contains(info.st_size) else { return nil }
        var buf = [UInt8](repeating:0,count:Int(info.st_size))
        guard read(fd,&buf,buf.count)==info.st_size else { return nil }
        let output = String(decoding:buf,as:UTF8.self).trimmingCharacters(in:.newlines)
        guard (output as NSString).deletingLastPathComponent == state.path else { return nil }
        return output
    }

    struct Snapshot {
        var cycles = [String:Int]()
        var coordinators = Set<String>()
    }

    static func active(in windows:[WorkspaceInfo]) -> Snapshot {
        var result = Snapshot()
        var scripts = [String:String]()
        var candidates = [String:String]()
        for w in windows {
            let folders = Set(w.terminals.compactMap { root($0.pid,name:w.name) })
            guard folders.count == 1, let folder = folders.first,
                  let output = currentOutput(folder) else { continue }
            candidates[w.token] = output
            scripts[folder.appendingPathComponent("loop/loop.sh").path] = w.token
        }
        guard !candidates.isEmpty else { return result }
        var pids = [Int32](repeating:0,count:max(64,Int(proc_listallpids(nil,0))+64))
        let count = proc_listallpids(&pids,Int32(pids.count*MemoryLayout<Int32>.stride))
        var buffer = [CChar](repeating:0,count:256)
        for pid in pids.prefix(max(0,Int(count))) where pid > 1 {
            guard proc_name(pid,&buffer,256)>0 else { continue }
            let name = String(cString:buffer)
            guard name=="codex" || name=="claude" || name=="bash" else { continue }
            var node = vnode_fdinfowithpath()
            let size = Int32(MemoryLayout.size(ofValue:node))
            guard proc_pidfdinfo(pid,name=="bash" ? 255 : STDOUT_FILENO,PROC_PIDFDVNODEPATHINFO,&node,size)==size else { continue }
            let path = withUnsafeBytes(of:node.pvip.vip_path) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
            if name == "bash" {
                // Bash holds the running script on fd 255. This alone never counts as work.
                if let token = scripts[path] { result.coordinators.insert(token) }
                continue
            }
            for (token,expected) in candidates where workerMatches(
                name:name,output:path,expected:expected,writable:node.pfi.fi_openflags & UInt32(FWRITE) != 0
            ) {
                let parts = (path as NSString).lastPathComponent.split(separator:"-")
                result.cycles[token] = Int(parts[2])
            }
            if result.cycles.count == candidates.count { break }
        }
        return result
    }
}
