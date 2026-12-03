#!/bin/bash
set -eu
cd "$(dirname "$0")"
release="$PWD/build/release/TapTap"
archive="峡谷餐厅-Godot原版-十英雄.zip"
if [[ ! -s "$release/压缩版/$archive" ]]; then
    if [[ ! -s "$release/$archive" ]]; then
        python3 tools/build_godot_h5.py
    fi
    uv run tools/compress_godot_h5.py
fi
export CANYON_H5_PACKAGE_DIR="$release/压缩版"
exec "$PWD/tools/web/启动TapTap-H5试玩.command" "$@"
