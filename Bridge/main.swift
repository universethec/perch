import Foundation
import Darwin

// A passive observer. Never print to stdout or return a permission decision.
func observe() throws {
    guard CommandLine.arguments.count == 2, ["Claude","Codex"].contains(CommandLine.arguments[1]) else { return }
    let input = FileHandle.standardInput
    var buffer = Data()
    while let chunk = try input.read(upToCount:65536), !chunk.isEmpty {
        guard buffer.count + chunk.count <= 2_097_152 else { return }
        buffer.append(chunk)
    }
    guard let object = try JSONSerialization.jsonObject(with:buffer) as? [String:Any],
          let event = object["hook_event_name"] as? String,
          object["agent_id"] == nil else { return }
    let provider = CommandLine.arguments[1]
    let status:String
    switch event {
    case "UserPromptSubmit","PreToolUse","PostToolUse","PostToolUseFailure": status = "running"
    case "PermissionRequest": status = "approval"
    case "Notification":
        guard provider == "Claude",
              object["notification_type"] as? String == "permission_prompt" else { return }
        status = "waiting"
    case "Stop": status = "done"
    case "SessionEnd","Interrupt","StopFailure": status = "stopped"
    default: return
    }
    let terminals = BridgeCache.read().flatMap { $0.terminals }
    var pid = getppid()
    for _ in 0..<18 {
        guard pid > 1 else { return }
        let matches = terminals.filter { $0.pid == pid }
        if !matches.isEmpty {
            guard matches.count == 1, let birth = BridgeCache.birth(pid) else { return }
            let signal = AgentSignal(agent:provider,pid:pid,birth:birth,time:BridgeCache.now,status:status)
            let url = BridgeCache.directory.appendingPathComponent(matches[0].id+".signal")
            try JSONEncoder().encode(signal).write(to:url,options:.atomic)
            return
        }
        var info = proc_bsdinfo()
        let n = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&info,n) == n else { return }
        pid = Int32(info.pbi_ppid)
    }
}

umask(0o077)
try? observe()
