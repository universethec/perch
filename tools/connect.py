"""One-time, opt-in connection for local CLI events. Run without flags to preview."""
import argparse
import json
import os
from pathlib import Path
import stat
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HOOK = '"$HOME/Library/Application Support/Perch/perch-observer"'
COMMON = ['UserPromptSubmit', 'PreToolUse', 'PostToolUse', 'PermissionRequest', 'Stop', 'SessionEnd', 'Interrupt']
EVENTS = {'Claude': COMMON + ['PostToolUseFailure', 'StopFailure', 'Notification'], 'Codex': COMMON}
FILES = {'Claude': '.claude/settings.json', 'Codex': '.codex/hooks.json'}


def updated(data, provider, disconnect=False):
    hooks = data.setdefault('hooks', {})
    count = 0
    for event in EVENTS[provider]:
        group = {'hooks': [{'type': 'command', 'command': HOOK+' '+provider, 'timeout': 2}]}
        if event == 'Notification':
            group['matcher'] = 'permission_prompt'
        entries = hooks.get(event, [])
        if not isinstance(entries, list):
            raise ValueError(f'Unexpected hook configuration for {event}')
        if disconnect and group in entries:
            entries.remove(group)
            if not entries:
                del hooks[event]
            count += 1
        elif not disconnect and group not in entries:
            hooks.setdefault(event, []).append(group)
            count += 1
    return count


def prepare(path, provider, disconnect=False):
    if path.is_symlink():
        raise ValueError(f'Check linked settings manually: {path.name}')
    before = path.read_bytes() if path.exists() else None
    data = json.loads(before or b'{}')
    count = updated(data, provider, disconnect)
    print(provider, count, 'Perch event changes')
    return path, before, (json.dumps(data, ensure_ascii=False, indent=2)+'\n').encode() if count else before


def replace(path, before, after, mode):
    if before == after:
        return
    path.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        f.write(after)
        f.flush()
        os.fchmod(f.fileno(),mode)
    if path.is_symlink() or (path.read_bytes() if path.exists() else None) != before:
        raise RuntimeError('Settings changed during setup. Existing files left intact.')
    os.replace(f.name,path)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply',action='store_true')
    parser.add_argument('--disconnect',action='store_true')
    args = parser.parse_args()
    home = Path.home()
    changes = [prepare(home/name,provider,args.disconnect) for provider,name in FILES.items() if (home/name).exists()]
    if not args.apply:
        print('Preview only. No configuration written.')
    else:
        if not args.disconnect:
            observer = home/'Library/Application Support/Perch/perch-observer'
            binary = ROOT/'build/perch-observer'
            subprocess.run(['swiftc','-O','-module-cache-path',str(ROOT/'build/cache'),
                            'Sources/Activity.swift','Bridge/main.swift','-o',str(binary)],cwd=ROOT,check=True)
            replace(observer,observer.read_bytes() if observer.exists() else None,binary.read_bytes(),0o700)
        for path, before, after in changes:
            replace(path,before,after,stat.S_IMODE(path.stat().st_mode))
        print('Existing unrelated hooks preserved. Check /hooks in Codex for trust requests.')
