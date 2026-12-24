#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH:/Applications/Visual Studio Code.app/Contents/Resources/app/bin"
for python in python3 python3.15 python3.14 python3.13 python3.12 python3.11; do
    if "$python" -c 'import tomllib' >/dev/null 2>&1; then
        exec "$python" -B tools/setup_perch.py "$@"
    fi
done
echo "Perch setup needs Python 3.11 or later." >&2
exit 1
