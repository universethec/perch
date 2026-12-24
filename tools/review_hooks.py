"""Inspect exact Perch entries via Codex. New trust requires explicit review."""
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import sys
import tomllib
import connect

HOME = Path.home()
CODEX = Path(os.environ.get("CODEX_HOME") or HOME/".codex").expanduser().resolve()
OBSERVER = HOME/"Library/Application Support/Perch/perch-observer"
COMMAND = connect.HOOK + " Codex"


def listing():
    def timeout(*_):
        raise TimeoutError("Codex did not return its hook list")
    p = subprocess.Popen(["codex", "app-server"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL, text=True)
    def rpc(i, method, params):
        message = dict(method=method, params=params)
        if i:
            message["id"] = i
        print(json.dumps(message), file=p.stdin, flush=True)
        if i:
            for line in p.stdout:
                response = json.loads(line)
                if response.get("id") == i:
                    if "error" in response:
                        raise RuntimeError("Codex rejected " + method + ". Check /hooks.")
                    return response["result"]
            raise RuntimeError("Codex stopped before returning " + method)
    old = signal.signal(signal.SIGALRM, timeout)
    signal.alarm(15)
    try:
        rpc(1, "initialize", dict(clientInfo=dict(name="perch_check", version="0.1.0"),
                                  capabilities=dict(experimentalApi=True)))
        rpc(None, "initialized", {})
        result = rpc(2, "hooks/list", dict(cwds=[str(connect.ROOT)]))["data"]
        if len(result) != 1 or result[0]["errors"]:
            raise RuntimeError("Hook loading failed. Check /hooks.")
        return result[0]["hooks"]
    finally:
        signal.alarm(0)
        signal.signal(signal.SIGALRM, old)
        p.terminate()
        p.wait(timeout=5)


def checked(rows, file, content):
    hooks = json.loads(content)["hooks"]
    found = {}
    for h in rows:
        if h.get("command") != COMMAND or h.get("sourcePath") != str(file):
            continue
        name = h["eventName"]
        event = name[0].upper() + name[1:]
        slug = re.sub(r"(?<!^)(?=[A-Z])", "_", event).lower()
        match = re.fullmatch(re.escape(str(file) + ":" + slug) + r":([0-9]+):0", h["key"])
        if (not match or event not in connect.EVENTS["Codex"] or event in found
            or h["source"] != "user" or h["handlerType"] != "command" or h["async"]
            or h["matcher"] is not None or h["timeoutSec"] != 2 or not h["enabled"]
            or h["isManaged"] or h["trustStatus"] not in ("trusted", "untrusted")
            or not h["currentHash"]):
            raise ValueError(f"Unexpected or modified Perch hook for {event}. Review /hooks.")
        group = hooks[event][int(match[1])]
        if group != {"hooks":[{"type":"command","command":COMMAND,"timeout":2}]}:
            raise ValueError(f"Definition changed for {event}. Review /hooks.")
        found[event] = h
    if set(found) != set(connect.EVENTS["Codex"]):
        raise ValueError("Missing or unexpected Perch entries. Check the user hooks file.")
    return found


def additions(original, pending):
    parsed = tomllib.loads(original.decode())
    states = parsed.setdefault("hooks",{}).setdefault("state",{})
    extra = ""
    for h in pending.values():
        key = h["key"]
        if key in states:
            raise ValueError("Existing hook state found. Review /hooks instead.")
        digest = h["currentHash"]
        extra += f'\n[hooks.state.{json.dumps(key,ensure_ascii=False)}]\ntrusted_hash = {json.dumps(digest)}\n'
        states[key] = {"trusted_hash":digest}
    after = original + extra.encode()
    if tomllib.loads(after.decode()) != parsed:
        raise ValueError("Unexpected change to unrelated settings")
    return after


def review(confirm=None):
    file = CODEX/"hooks.json"
    cfg = CODEX/"config.toml"
    content = file.read_bytes()
    found = checked(listing(),file,content)
    pending = {e:h for e,h in found.items() if h["trustStatus"] == "untrusted"}
    print(f"Codex · {len(found)-len(pending)}/{len(found)} Perch hooks trusted")
    if not pending:
        return True
    print("Pending:", ", ".join(sorted(pending)))
    if not confirm:
        return False
    if any(p.is_symlink() or p.stat().st_uid != os.getuid() or p.stat().st_mode & 0o022
           for p in (cfg,file,OBSERVER,OBSERVER.parent)):
        raise ValueError("Check file ownership and permissions before reviewing hooks")
    binary = OBSERVER.read_bytes()
    if not binary or binary != (connect.ROOT/"build/perch-observer").read_bytes():
        raise ValueError("Installed observer differs from the local build. Review /hooks.")
    original = cfg.read_bytes()
    after = additions(original,pending)
    print("Each listed event runs", COMMAND, "with a two-second timeout.")
    if not confirm(set(pending)):
        return False
    if (file.read_bytes()!=content or OBSERVER.read_bytes()!=binary or
        checked(listing(),file,content)!=found):
        raise RuntimeError("Hooks changed during review. Run setup again.")
    connect.replace(cfg,original,after,stat.S_IMODE(cfg.stat().st_mode))
    if cfg.read_bytes()!=after:
        raise RuntimeError("Check the updated Codex settings.")
    return review()


def ask(events):
    if not sys.stdin.isatty():
        return False
    return input("Trust these exact Perch entries? Type TRUST to approve: ").strip() == "TRUST"
