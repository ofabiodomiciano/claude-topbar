#!/bin/sh
# Gera docs/*.png e docs/trabalhando.gif para o README (precisa de ffmpeg).
set -e
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
swiftc -O -suppress-warnings -o "$tmp/art" tools/readme-art/main.swift Sources/Mascot.swift -framework Cocoa
"$tmp/art" docs
ffmpeg -loglevel error -y -framerate 20 -i docs/frames/f%03d.png \
  -vf "scale=1100:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=sierra2_4a" \
  docs/trabalhando.gif
rm -rf docs/frames "$tmp"
ls -la docs
