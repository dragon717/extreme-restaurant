#!/bin/zsh
cd -- "${0:A:h}" || exit 1
engine="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$engine" ]]; then engine="$(command -v godot || command -v godot4)"; fi
if [[ -z "$engine" ]]; then echo "请安装 Godot 4.6.3，或设置 GODOT_BIN。"; exit 1; fi
exec "$engine" --path "$PWD" res://tools/gm/lab.tscn
