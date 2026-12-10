#!/bin/sh
set -eu
src=$(CDPATH='' cd "$(dirname "$0")" && pwd)
assets="$src/../../assets/games"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"${GODOT:-godot}" --headless --path "$src" --import
"${GODOT:-godot}" --headless --path "$src" --export-release Web "$tmp/game.html"
# Both titles use the same single-threaded Godot engine. Check before sharing binaries.
gzip -dc "$assets/gomoku/game.wasm.gz" | cmp - "$tmp/game.wasm"
for file in game.js game.audio.worklet.js game.audio.position.worklet.js; do
    cmp "$assets/gomoku/$file" "$tmp/$file"
done
cp "$tmp/game.html" "$tmp/game.pck" "$assets/xiangqi/"
