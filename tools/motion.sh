#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/film
cat tools/Art.swift tools/Showcase.swift > build/film/main.swift
swiftc -D SHOWCASE -O -module-cache-path build/cache build/film/main.swift -o build/film/render
build/film/render | ffmpeg -y -loglevel error -f rawvideo -pixel_format rgba -video_size 1920x1056 -framerate 30 -i pipe:0 -vf 'scale=1920:1056:out_color_matrix=bt709,format=yuv420p' -c:v libx264 -preset fast -crf 15 -movflags +faststart -colorspace bt709 -an build/film/Perch.mp4
ffmpeg -y -loglevel error -i build/film/Perch.mp4 -vf 'fps=20,scale=960:528:flags=lanczos,palettegen=stats_mode=full' -frames:v 1 -update 1 build/film/colors.png
ffmpeg -y -loglevel error -i build/film/Perch.mp4 -i build/film/colors.png -lavfi 'fps=20,scale=960:528:flags=lanczos[v];[v][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle' -loop 0 build/film/perch.gif
cp build/film/perch.gif assets/perch.gif
