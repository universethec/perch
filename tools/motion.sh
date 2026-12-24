#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/frames build/Perch.iconset
swiftc -module-cache-path build/cache tools/Art.swift -o build/art
build/art --motion
ffmpeg -y -loglevel error -framerate 20 -i 'build/frames/%03d.png' -frames:v 180 -filter_complex 'split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle' -loop 0 assets/perch.gif
