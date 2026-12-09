#!/bin/sh
set -eu
game_dir=$(CDPATH='' cd "$(dirname "$0")" && pwd)
assets_dir="$game_dir/../../assets/games/gomoku"
mkdir -p "$assets_dir"
"${GODOT:-godot}" --headless --path "$game_dir" --import
"${GODOT:-godot}" --headless --path "$game_dir" --export-release Web "$assets_dir/game.html"
gzip -nf9 "$assets_dir/game.wasm"
