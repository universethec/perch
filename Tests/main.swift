import Foundation
import CoreGraphics
for count in [0,1,2,4,7,9,10,19,64] {
    var p = Pages(count)
    for page in 0..<max(1,(count+8)/9) {
        precondition(p.index == page)
        for n in 1...9 {
            let target = page*9+n-1
            precondition(p.target(n) == (target < count ? target : nil))
        }
        precondition(p.target(0) == nil && p.target(10) == nil)
        p.move(1)
    }
    p.move(-100)
    precondition(p.index == 0)
}
precondition(Label("index.ts — Example — Visual Studio Code").name == "Example")
precondition(Label("Untitled").name == "Untitled")
precondition(Label("").name == "VS Code")
precondition(Label("Readme — Tools").detail == "Readme")
print("Window labels and page selection passed")

let mac = CGRect(x:0,y:0,width:1728,height:1117)
let island = HoverZone(frame:mac,left:771,right:956,inset:32)
for x in [771,779,864,951,956] {
    for y in [1085,1116,1117] {
        precondition(island.contains(CGPoint(x:x,y:y)))
    }
}
for outside in [CGPoint(x:760,y:1117), CGPoint(x:964,y:1117),CGPoint(x:864,y:1084),CGPoint(x:864,y:1118)] {
    precondition(!island.contains(outside))
}
let other = HoverZone(frame:CGRect(x:-1800,y:500,width:1800,height:900),left:nil,right:nil,inset:0)
precondition(other.contains(CGPoint(x:-900,y:1400)))
precondition(!other.contains(CGPoint(x:-900,y:1380)))
var hoverTest = HoverGate()
for _ in 0..<100 {
    precondition(hoverTest.sample(inside:true,dragging:false))
    precondition(!hoverTest.sample(inside:true,dragging:false))
    hoverTest.dismiss(inside:true)
    precondition(!hoverTest.sample(inside:true,dragging:false))
    precondition(!hoverTest.sample(inside:false,dragging:false))
    precondition(hoverTest.sample(inside:true,dragging:false))
    hoverTest.dismiss(inside:false)
}
precondition(!hoverTest.sample(inside:true,dragging:true))
precondition(!hoverTest.sample(inside:true,dragging:false))
precondition(!hoverTest.sample(inside:false,dragging:false))
precondition(hoverTest.sample(inside:true,dragging:false))
print("Passed physical island edges, external display, drag suppression and 100 repeated returns")
let waiting = TerminalInfo(id:"A",pid:1,state:"running",agent:"Claude",status:"waiting")
let running = TerminalInfo(id:"B",pid:2,state:"running")
let failed = TerminalInfo(id:"C",pid:3,state:"error")
let window = WorkspaceInfo(token:"test",name:"Example",updated:0,terminals:[running,waiting,failed])
precondition(window.lead?.id == "A")
precondition(WorkspaceInfo.match("Example",among:["Example"],snapshots:[window]) != nil)
precondition(WorkspaceInfo.match("Example",among:["Example","Example"],snapshots:[window]) == nil)
precondition(WorkspaceInfo.match("Example",among:["Example"],snapshots:[window,window]) == nil)
precondition(WorkspaceInfo.match("Other",among:["Other"],snapshots:[window]) == nil)
print("Terminal priority and ambiguous window checks passed")
var shortcutEdge = ShortcutEdge()
for _ in 0..<100 {
    precondition(shortcutEdge.pressed(true))
    precondition(!shortcutEdge.pressed(true))
    precondition(!shortcutEdge.pressed(false))
}
precondition(ShortcutEdge.shouldClose(visible:true, folding:false))
precondition(!ShortcutEdge.shouldClose(visible:false, folding:false))
precondition(!ShortcutEdge.shouldClose(visible:true, folding:true))
precondition(ExitTiming.grace + ExitTiming.fold <= 0.21)
print("Passed shortcut repeat, toggle, reopen and exit timing checks")

func sampleStatus(_ kind:String, _ agent:String? = "Codex") -> TerminalInfo {
    TerminalInfo(id:UUID().uuidString,pid:1,state:kind,agent:agent,status:kind)
}
func summary(_ entries:[TerminalInfo]) -> WorkspaceInfo {
    WorkspaceInfo(token:"test",name:"Example",updated:0,terminals:entries)
}
let openAgent = sampleStatus("open")
let keepAwake = sampleStatus("utility",nil)
let active = sampleStatus("running")
let mixed = summary([active,waiting,active,keepAwake])
precondition(mixed.summary == "2 working · 1 waiting")
precondition(mixed.lead?.kind == "waiting")
precondition(summary([keepAwake,openAgent,openAgent]).summary == "2 agents open")
precondition(summary([keepAwake]).summary == "Keep awake")
precondition(summary([sampleStatus("idle","Claude")]).summary == "Claude · Idle")
precondition(summary([openAgent, sampleStatus("shell",nil)]).summary == "Codex · Open")
precondition(summary([active,openAgent]).summary == "1 working · 1 open")
precondition(summary([sampleStatus("approval"),active]).summary == "1 working · 1 request")
precondition(summary([active,sampleStatus("open","Claude"),waiting]).summary == "1 working · 1 waiting")
precondition(summary([sampleStatus("shell",nil)]).summary == "Shell idle")
precondition(LiveStatus.codexMarker("2026-12-24T13:42:16.886816Z TRACE push_delta: ignored") == true)
precondition(!LiveStatus.codexMarker("text containing TRACE push_delta:"))
precondition(!LiveStatus.codexMarker("2026-12-24T13:42:16.886816Z DEBUG connected"))
print("Mixed project statuses, utility exclusion and marker tests passed")
precondition(summary([active,sampleStatus("active"),waiting]).summary == "2 active · 1 waiting")
precondition(summary([failed,openAgent]).summary == "1 failed · 1 open")
precondition(summary([keepAwake, sampleStatus("shell",nil)]).lead?.kind != "running")

let output = "/sample/loop/state/worker-codex-15-try0.ABC123"
precondition(LoopActivity.workerMatches(name:"codex",output:output,expected:output,writable:true))
precondition(!LoopActivity.workerMatches(name:"codex",output:output,expected:output+"X",writable:true))
precondition(!LoopActivity.workerMatches(name:"codex",output:output,expected:output,writable:false))
precondition(!LoopActivity.workerMatches(name:"bash",output:output,expected:output,writable:true))
var background = summary([sampleStatus("idle","Claude")])
precondition(background.displayState == "followUp")
background.inLoop = true
precondition(background.displayState == "loop" && background.summary == "In loop")
background.terminals.append(waiting)
precondition(background.displayState == "waiting" && background.summary == "In loop · 1 waiting")
background.inLoop = false
precondition(background.displayState == "waiting")
precondition(summary([sampleStatus("idle"),active]).displayState == "running")
precondition(!summary([sampleStatus("open")]).needsFollowUp)
print("Live loop, old output, idle, active and explicit wait precedence passed")
precondition(Guidance.next([0,0,0,1,0]) == 3)
precondition(Guidance.next([1,0,3,3,2]) == 2)
precondition(Guidance.next([0,0]) == nil)
let testNow = 2_000_000_000.0
var idleAgent = sampleStatus("idle","Claude")
idleAgent.observedAt = testNow-5400000
let follow = Guidance(summary([idleAgent]),now:testNow)
precondition(follow.action == "Give Claude a task" && follow.label == "Idle for 1h")
var oldOutput = openAgent
oldOutput.observedAt = testNow-180000
precondition(Guidance(summary([oldOutput]),now:testNow).label == "Last output 3m ago")
precondition(Guidance(summary([openAgent])).label == "Activity unknown")
precondition(Guidance(summary([openAgent])).priority == 0)
precondition(Guidance(mixed).priority > follow.priority)
precondition(Guidance(summary([active, idleAgent])).action == nil)
print("Next action, priority, idle duration and unknown-state checks passed")
var coordinator = summary([idleAgent])
coordinator.coordinatorOpen = true
precondition(coordinator.displayState == "between" && Guidance(coordinator).priority == 0)
coordinator.inLoop = true
coordinator.loopCycle = 15
precondition(Guidance(coordinator).label == "In loop · Cycle 15")
coordinator.terminals.append(waiting)
precondition(Guidance(coordinator).action == "Review permission")
print("Loop coordinator, live cycle and overriding permission checks passed")

// A quiet model is still running. A completed worker from a past turn is not.
let longTurn = TurnRecord(state:"inProgress",start:100,end:nil)
let finished = TurnRecord(state:"completed",start:200,end:230)
let laterWork = TurnRecord(state:"inProgress",start:210,end:nil)
precondition(TurnRecord.project([longTurn,finished])?.kind == "running")
precondition(TurnRecord.project([finished,laterWork])?.kind == "running")
precondition(TurnRecord.project([finished,longTurn])?.kind == "done")
precondition(TurnRecord.project([finished])?.time == 230000)
precondition(TurnRecord.project([TurnRecord(state:"interrupted",start:1,end:3)])?.kind == "stopped")
precondition(TurnRecord.project([]) == nil)
precondition(TurnRecord.project([TurnRecord(state:"unknown",start:4,end:nil)]) == nil)
precondition(CodexTurns.unique(["a","b"]) == nil)
precondition(CodexTurns.unique(["a"]) == "a")
print("Quiet work, completed turns, stop, active child and ambiguous launch checks passed")


precondition(Guidance.next([1,1,1],finishes:[30,0,50]) == 2)
precondition(Guidance.next([1,3,1],finishes:[30,0,50]) == 1)
var endedAgent = sampleStatus("done")
endedAgent.observedAt = testNow-90000
precondition(Guidance(summary([endedAgent,openAgent]),now:testNow).label == "Finished 1m ago · T1")
precondition(Guidance(summary([endedAgent,active]),now:testNow).action == nil)
var quietWorker = active
quietWorker.observedAt = testNow-121000
precondition(Guidance(summary([quietWorker,keepAwake]),now:testNow).label == "Working · 2m")
print("Fresh finishes outrank idle, input wins, concurrent work stays blue")

// Apply the timeout to each terminal before aggregating its window.
let cutoff = 3.0 * 3600 * 1000
var timed = sampleStatus("done")
timed.observedAt = testNow-cutoff+1
precondition(timed.presented(now:testNow, pause:nil).kind == "done")
timed.observedAt = testNow-cutoff
let old = timed.presented(now:testNow, pause:nil)
precondition(old.kind == "aged" && Guidance(summary([old]),now:testNow).priority == 0)
var dayOld = idleAgent
dayOld.observedAt = testNow-86400000
let dayOldWindow = summary([dayOld.presented(now:testNow,pause:nil)])
precondition(dayOldWindow.displayState == "aged" && Guidance(dayOldWindow,now:testNow).label == "Idle for 1d")
var longRunning = active
longRunning.observedAt = testNow-cutoff-60000
precondition(longRunning.presented(now:testNow,pause:nil).kind == "running")
let paused = waiting.presented(now:testNow,pause:testNow-1000)
precondition(paused.kind == "paused")
precondition(summary([paused,active]).displayState == "running")
precondition(summary([paused,active]).summary == "1 working · 1 paused")
precondition(summary([paused,waiting]).displayState == "waiting")
precondition(summary([paused,endedAgent]).needsFollowUp)
precondition(!summary([old,paused]).needsFollowUp)
precondition(summary([paused]).displayState == "paused")
precondition(Guidance(summary([paused]),now:testNow).priority == 0)
precondition(summary([old,endedAgent]).needsFollowUp)
precondition(Guidance(summary([old,endedAgent]),now:testNow).label == "Finished 1m ago · T2")
var loopWithPause = summary([paused])
loopWithPause.inLoop = true
precondition(loopWithPause.displayState == "loop")
print("3h boundary, independent pauses, mixed activity and background loop checks passed")

precondition(summary([endedAgent,active]).summary == "1 working · 1 finished")
precondition(summary([active,old]).summary == "1 working · 1 idle")
precondition(Guidance(summary([paused,quietWorker]),now:testNow).label == "1 working · 1 paused")
precondition(Guidance(summary([old,quietWorker]),now:testNow).label == "1 working · 1 idle")
precondition(Guidance(summary([paused,waiting])).action == "Review permission")
print("Mixed terminal summary and independent permission checks passed")

let samplePriorities = [0,1,0,3,1,0]
let order = AttentionLayout.order(samplePriorities, finishes:[0,80,0,5,120,0])
precondition(order == [3,4,1,0,2,5])
precondition(order.map { samplePriorities[$0] } == [3,1,1,0,0,0])
precondition(AttentionLayout.breaks([3,1,1,0,0,0]) == [3])
precondition(AttentionLayout.breaks([1,0,1,0]) == [1,2,3])
precondition(AttentionLayout.breaks([3,2,1]).isEmpty)
precondition(AttentionLayout.breaks([0,0]).isEmpty)
precondition(AttentionLayout.breaks([]).isEmpty)
precondition(AttentionLayout.order([0,0,0],finishes:[1,3,2]) == [0,1,2])
precondition(AttentionLayout.order([1,1,1],finishes:[2,2,2]) == [0,1,2])
precondition(!AttentionLayout.pending([dayOldWindow,loopWithPause,summary([paused])]))
precondition(AttentionLayout.pending([dayOldWindow,summary([endedAgent])]))
precondition(AttentionLayout.pending([summary([waiting,active])]))
print("Attention grouping, stable shortcuts, divider and amber dot checks passed")
