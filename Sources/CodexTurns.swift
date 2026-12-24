import Foundation
import Darwin
import SQLite3

struct TurnRecord {
    let state: String
    let start: Int64
    let end: Int64?

    struct Result {
        let kind: String
        let time: Double
    }

    static func project(_ turns:[TurnRecord]) -> Result? {
        guard let root = turns.first else { return nil }
        let relevant = turns.filter { $0.start >= root.start }
        if let busy = relevant.filter({ $0.state == "inProgress" && $0.end == nil }).min(by: { $0.start < $1.start }) {
            return Result(kind:"running",time:Double(busy.start)*1000)
        }
        guard ["completed","interrupted","failed"].contains(root.state), let stop = root.end else { return nil }
        let end = max(stop,relevant.compactMap(\.end).max() ?? stop)
        return Result(kind:root.state == "completed" ? "done" : "stopped",time:Double(end)*1000)
    }
}

// Read only turn metadata. Never select item contents, prompts, titles or answers.
// These tables are local implementation details. Unsupported schemas fail closed.
private final class MetadataDB {
    let db: OpaquePointer
    init?(_ url: URL) {
        var handle: OpaquePointer?
        let rc = sqlite3_open_v2(url.path,&handle,SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX,nil)
        guard rc == SQLITE_OK, let handle else { sqlite3_close(handle); return nil }
        db = handle
        sqlite3_busy_timeout(db,8)
    }
    deinit { sqlite3_close(db) }

    func rows(_ sql:String, _ args:[String]) -> [[String]]? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&stmt,nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        for (i,s) in args.enumerated() {
            guard sqlite3_bind_text(stmt,Int32(i+1),s,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) == SQLITE_OK else { return nil }
        }
        var result = [[String]]()
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_DONE: return result
            case SQLITE_ROW:
                result.append((0..<sqlite3_column_count(stmt)).map { col in
                    sqlite3_column_text(stmt,col).map { String(cString:$0) } ?? ""
                })
            default: return nil
            }
        }
    }
}

final class CodexTurns {
    private let state: MetadataDB
    private let history: MetadataDB
    private let locked: Set<String>
    private static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")

    private struct Client {
        let pid: Int32
        let birth: UInt64
        let cwd: String
    }

    private static func client(_ t:TerminalInfo) -> Client? {
        var info = proc_bsdinfo()
        let n=Int32(MemoryLayout.size(ofValue:info))
        guard t.pid>1, proc_pidinfo(t.pid,PROC_PIDTBSDINFO,0,&info,n)==n else { return nil }
        let pid=Int32(bitPattern:info.e_tpgid)
        var name=[CChar](repeating:0,count:256)
        guard pid>1,proc_name(pid,&name,256)>0,String(cString:name)=="codex",
              proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&info,n)==n,info.pbi_uid==getuid() else { return nil }
        var dir=proc_vnodepathinfo()
        let size=Int32(MemoryLayout.size(ofValue:dir))
        guard proc_pidinfo(pid,PROC_PIDVNODEPATHINFO,0,&dir,size)==size else { return nil }
        let path=withUnsafeBytes(of:dir.pvi_cdir.vip_path) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
        guard path.hasPrefix("/") else { return nil }
        return Client(pid:pid,birth:info.pbi_start_tvsec*1000+info.pbi_start_tvusec/1000,cwd:path)
    }

    // Only the explicit 'resume UUID' argument is used. Cache only the resulting
    // identifier, keyed by PID and creation time, never the command line.
    private static let launchLock = NSLock()
    private static var launches = [Int32:(UInt64,String?)]()
    private static func resumeID(_ c:Client) -> String? {
        let cached = launchLock.withLock { launches[c.pid] }
        if let cached, cached.0 == c.birth { return cached.1 }
        let proc=Process(), pipe=Pipe()
        proc.executableURL=URL(fileURLWithPath:"/bin/ps")
        proc.arguments=["-ww","-p",String(c.pid),"-o","args="]
        proc.standardOutput=pipe
        proc.standardError=FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return nil }
        let prefix=pipe.fileHandleForReading.readData(ofLength:512)
        pipe.fileHandleForReading.closeFile()
        let args=String(decoding:prefix,as:UTF8.self).split(whereSeparator:\.isWhitespace)
        var result:String?
        if let i=args.firstIndex(of:"resume"), i<=3, args.indices.contains(i+1) {
            let id=String(args[i+1])
            if UUID(uuidString:id) != nil { result=id.lowercased() }
        }
        launchLock.withLock {
            if launches.count>128 { launches.removeAll() }
            launches[c.pid]=(c.birth,result)
        }
        return result
    }

    // A lock file remaining on disk does not mean an agent is still running.
    private static func liveThreads() -> Set<String> {
        let prefix=home.appendingPathComponent("thread-writer-locks").path+"/"
        var pids=[Int32](repeating:0,count:max(64,Int(proc_listallpids(nil,0))+64))
        let count=proc_listallpids(&pids,Int32(pids.count*4))
        let stride=MemoryLayout<proc_fdinfo>.stride
        var fds=[proc_fdinfo](repeating:proc_fdinfo(),count:2048)
        var buffer=[CChar](repeating:0,count:256)
        var live=Set<String>()
        for pid in pids.prefix(max(0,Int(count))) where pid>1 {
            guard proc_name(pid,&buffer,256)>0,String(cString:buffer)=="codex" else { continue }
            let n=Int(proc_pidinfo(pid,PROC_PIDLISTFDS,0,&fds,Int32(fds.count*stride)))/stride
            for fd in fds.prefix(max(0,n)) where fd.proc_fdtype==PROX_FDTYPE_VNODE {
                var node=vnode_fdinfowithpath()
                let bytes=Int32(MemoryLayout.size(ofValue:node))
                guard proc_pidfdinfo(pid,fd.proc_fd,PROC_PIDFDVNODEPATHINFO,&node,bytes)==bytes,
                      node.pfi.fi_openflags & UInt32(FWRITE) != 0 else { continue }
                let path=withUnsafeBytes(of:node.pvip.vip_path) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
                guard path.hasPrefix(prefix),path.hasSuffix(".lock") else { continue }
                let id=String(path.dropFirst(prefix.count).dropLast(5))
                if UUID(uuidString:id) != nil { live.insert(id) }
            }
        }
        return live
    }

    init?() {
        guard let db=MetadataDB(Self.home.appendingPathComponent("state_5.sqlite")),
              let h=MetadataDB(Self.home.appendingPathComponent("thread_history_1.sqlite")) else { return nil }
        state=db
        history=h
        locked=Self.liveThreads()
    }

    static func unique(_ matches:[String]) -> String? { matches.count==1 ? matches.first : nil }

    private func match(_ c:Client) -> String? {
        if let id=Self.resumeID(c) { return locked.contains(id) ? id : nil }
        let sql = """
        SELECT id FROM threads WHERE archived=0 AND source='vscode' AND cwd=?
          AND created_at_ms BETWEEN ? AND ? LIMIT 2
        """
        guard let rows=state.rows(sql,[c.cwd,String(c.birth-1000),String(c.birth+8000)]),
              let id=Self.unique(rows.map{$0[0]}),locked.contains(id) else { return nil }
        return id
    }

    private func turn(_ id:String) -> TurnRecord.Result? {
        let children = """
        WITH RECURSIVE tree(id) AS (
          SELECT ? UNION SELECT child_thread_id FROM thread_spawn_edges
          JOIN tree ON parent_thread_id=tree.id WHERE status='open' LIMIT 128
        ) SELECT id FROM tree
        """
        guard let ids=state.rows(children,[id]),ids.count<128 else { return nil }
        var turns=[TurnRecord]()
        for thread in [id]+ids.map({$0[0]}).filter({$0 != id && locked.contains($0)}) {
            guard let records=history.rows("SELECT status,started_at,completed_at FROM thread_turns WHERE thread_id=? ORDER BY rollout_ordinal DESC LIMIT 1",[thread]) else { return nil }
            guard let r=records.first, let start=Int64(r[1]) else {
                if thread==id { return nil }
                continue
            }
            turns.append(TurnRecord(state:r[0],start:start,end:Int64(r[2])))
        }
        return TurnRecord.project(turns)
    }

    func statuses(_ windows:[WorkspaceInfo]) -> [String:TurnRecord.Result] {
        let clients = windows.flatMap(\.terminals).compactMap { t -> (String,String)? in
            guard t.agent=="Codex",let c=Self.client(t),let id=match(c) else { return nil }
            return (t.id,id)
        }
        var result=[String:TurnRecord.Result]()
        for (terminal,id) in clients where clients.filter({$0.1==id}).count==1 {
            if let status=turn(id) { result[terminal]=status }
        }
        return result
    }
}
