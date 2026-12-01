#!/bin/sh
# Gera o vídeo vertical e o post de divulgação. Uso: tools/promo/render.sh <pasta-de-saída> [trilha.mp3]
set -e
cd "$(dirname "$0")/../.."
OUT="$1"; MUSIC="$2"
mkdir -p "$OUT"
tmp=$(mktemp -d)
swiftc -O -suppress-warnings -o "$tmp/promo" tools/promo/main.swift Sources/Mascot.swift -framework Cocoa
"$tmp/promo" "$tmp/frames" video
"$tmp/promo" "$OUT/claude-topbar-post.png" post
if [ -n "$MUSIC" ]; then
  ffmpeg -loglevel error -y -framerate 30 -i "$tmp/frames/f%04d.png" -i "$MUSIC" \
    -filter_complex "[1:a]atrim=0:16,afade=t=in:d=0.3,afade=t=out:st=14.8:d=1.2,loudnorm=I=-14:TP=-1.5[a]" \
    -map 0:v -map "[a]" -c:v libx264 -pix_fmt yuv420p -crf 18 -preset slow -c:a aac -b:a 192k -shortest -movflags +faststart \
    "$OUT/claude-topbar-reel.mp4"
else
  ffmpeg -loglevel error -y -framerate 30 -i "$tmp/frames/f%04d.png" -c:v libx264 -pix_fmt yuv420p -crf 18 -movflags +faststart "$OUT/claude-topbar-reel.mp4"
fi
rm -rf "$tmp"
ls -la "$OUT"
