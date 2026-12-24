import json, os, pathlib, subprocess, tempfile, time, uuid

root = pathlib.Path(tempfile.mkdtemp(dir='build')).absolute()
key = str(uuid.uuid4())
terminal = str(uuid.uuid4())
other = str(uuid.uuid4())
record = dict(token=key, name="Sample", updated=time.time()*1000, terminals=[
    dict(id=terminal,pid=os.getpid(),state="unknown"),
    dict(id=other,pid=0,state="unknown")])
(root/(key+".json")).write_text(json.dumps(record))
target = root/(terminal+".signal")
def send(provider, event, **fields):
    payload=dict(hook_event_name=event,prompt="private prompt",**fields)
    result=subprocess.run(["build/observer-test",provider],input=json.dumps(payload),
        capture_output=True,text=True,env={**os.environ,"PERCH_TEST_DIR":str(root)})
    assert result.returncode==0 and not result.stdout and not result.stderr
    assert not (root/(other+".signal")).exists()
    if target.exists():
        data=json.loads(target.read_text())
        assert set(data)=={"pid","birth","time","agent","status"}
        return data["status"]

assert send("Codex","UserPromptSubmit")=="running"
assert send("Codex","PermissionRequest")=="approval"
assert send("Codex","PostToolUse")=="running"
assert send("Codex","Interrupt")=="stopped"
assert send("Claude","Notification",notification_type="permission_prompt")=="waiting"
assert send("Claude","Stop")=="done"
assert send("Claude","Notification",notification_type="idle_prompt")=="done"
assert send("Claude","PreToolUse",agent_id="child")=="done"
print("Passed isolated hook routing, redaction, auto-approval, idle and interruption checks")
