"""Connect the installed Perch app, leaving its signature and Accessibility grant intact."""
from pathlib import Path
import argparse
import json
import os
import shutil
import stat
import subprocess
import sys
import time
import uuid

import connect
import review_hooks

HOME = Path.home()
ROOT = connect.ROOT
CACHE = HOME / "Library/Caches/com.universethec.perch"
APP = Path("/Applications/Perch.app")
EXTENSION = "universethec.perch-windows"
BINARY = ROOT / "build/perch-observer"


def run(*cmd):
    subprocess.run(cmd, check=True, cwd=ROOT, timeout=120)


def code_bridge(check):
    if not shutil.which("code"):
        raise RuntimeError("VS Code CLI missing. Install Visual Studio Code first.")
    def installed():
        output = subprocess.check_output(["code", "--list-extensions", "--show-versions"],
                                         text=True, timeout=30)
        return next((s for s in output.splitlines() if s.startswith(EXTENSION+"@")), None)
    version = installed()
    if not version and not check:
        run(sys.executable, "tools/package-bridge.py")
        run("code", "--install-extension", str(ROOT/"build/perch-windows.vsix"))
        version = installed()
    print("VS Code ·", version or "connector missing")
    return bool(version)


def providers(check):
    changes = []
    for provider, name in connect.FILES.items():
        path = HOME / name
        if not path.exists() and not shutil.which(provider.lower()):
            continue
        if provider == "Codex" and review_hooks.CODEX != HOME/".codex":
            raise RuntimeError("Custom CODEX_HOME detected. Skipping changes to avoid the wrong profile.")
        if provider == "Claude" and os.getenv("CLAUDE_CONFIG_DIR") not in (None,str(HOME/".claude")):
            raise RuntimeError("Custom Claude profile detected. Check settings before connecting.")
        if path.exists() and not path.stat().st_size:
            raise RuntimeError(f"Empty {provider} settings file. Inspect it before setup.")
        changes.append((provider, *connect.prepare(path, provider)))
    if not changes:
        raise RuntimeError("No supported local CLI found.")
    observer = review_hooks.OBSERVER
    if not observer.exists() and not check:
        run("swiftc","-O","-module-cache-path",str(ROOT/"build/cache"),
            "Sources/Activity.swift","Bridge/main.swift","-o",str(BINARY))
        connect.replace(observer,None,BINARY.read_bytes(),0o700)
    if not observer.is_file() or not os.access(observer,os.X_OK):
        print("Perch observer missing or not executable.")
        return False
    if observer.is_symlink() or observer.stat().st_uid != os.getuid() or observer.stat().st_mode & 0o022:
        raise RuntimeError("Review observer ownership and permissions.")
    if BINARY.is_file() and observer.read_bytes() != BINARY.read_bytes():
        raise RuntimeError("Observer differs from this build. No automatic replacement.")
    run("codesign","--verify","--strict",str(observer))
    ready = True
    for provider,path,before,after in changes:
        if before != after:
            if check:
                ready = False
                continue
            mode = stat.S_IMODE(path.stat().st_mode) if before is not None else 0o600
            connect.replace(path,before,after,mode)
        if path.read_bytes() != after or connect.updated(json.loads(path.read_bytes()),provider):
            raise RuntimeError(f"Could not verify {provider} settings.")
        print(f"{provider} · {len(connect.EVENTS[provider])} entries installed")
        if provider == "Codex":
            ready = review_hooks.review(None if check else review_hooks.ask) and ready
    return ready


def snapshots(root):
    now = time.time()*1000
    results = []
    for file in root.glob("*.json"):
        try:
            if file.is_symlink() or file.stat().st_size > 262144:
                continue
            data = json.loads(file.read_bytes())
            if file.stem != str(uuid.UUID(data["token"])) or abs(now-data["updated"]) >= 13000:
                continue
            terminals = []
            for t in data["terminals"]:
                event = root / (str(uuid.UUID(t["id"]))+".signal")
                status = None
                if event.is_file() and not event.is_symlink() and event.stat().st_size < 1024:
                    e = json.loads(event.read_bytes())
                    if e["pid"] == t["pid"] and 0 <= now-e["time"] < 120000 and e["agent"] in connect.FILES:
                        status = e["agent"]
                terminals.append((t.get("agent"),status))
            results.append(terminals)
        except (OSError,ValueError,TypeError,KeyError,AttributeError):
            continue
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true",help="Report only, without installing or changing preferences.")
    args = parser.parse_args()
    if sys.platform != "darwin" or os.geteuid()==0:
        raise RuntimeError("Run as your regular Mac user.")
    if not APP.is_dir():
        raise RuntimeError("Install the Perch source build in Applications first.")
    run("codesign","--verify","--strict",str(APP))
    if not args.check:
        (ROOT/"build").mkdir(exist_ok=True)
    ready = code_bridge(args.check)
    ready = providers(args.check) and ready
    if not args.check and subprocess.run(["pgrep","-x","Perch"],capture_output=True).returncode:
        run("open",str(APP))
    data = snapshots(CACHE)
    if not data and not args.check:
        for _ in range(5):
            time.sleep(1)
            data = snapshots(CACHE)
            if data:
                break
    terminals = [entry for window in data for entry in window]
    print(f"Live · {len(data)} windows, {len(terminals)} terminals")
    for provider in connect.FILES:
        sessions = sum(a==provider for a,_ in terminals)
        signals = sum(b==provider for _,b in terminals)
        print(f"{provider} · {sessions} detected, {signals} with recent events")
    if not ready:
        print("Setup incomplete. Review missing components and any untrusted Perch entries via /hooks.")
        return 2
    print("Connectors configured. Accessibility and end-to-end window switching are separate checks.")
    if not data:
        print("Open a trusted local VS Code folder. Check Perch Windows is enabled.")
    elif any(a and not b for a,b in terminals):
        print("An idle agent can be quiet. Try a new turn. If an older session still shows no signal, resume it in a fresh CLI process.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, RuntimeError, OSError, subprocess.SubprocessError, KeyError) as e:
        sys.exit(f"Setup stopped: {e}")
