#!/bin/bash
set -eu
cd "$(dirname "$0")"
exec python3 - "$@" <<'PY'
from functools import partial
from hashlib import sha256
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.error import URLError
from urllib.request import urlopen
from zipfile import ZipFile
import os
import signal
import subprocess
import sys

packages = {
    "峡谷餐厅-Godot原版-十英雄.zip": 17625 if Path.cwd().name == "压缩版" else 17624,
    "峡谷餐厅-离线JavaScript.zip": 17627,
}
archives = [Path(name) for name in packages if Path(name).is_file()]
if len(archives) != 1:
    raise SystemExit("请将启动文件与对应的峡谷餐厅游戏 ZIP 放在同一目录，每个目录保留一个试玩包。")
archive = archives[0]
port = int(os.environ.get("CANYON_H5_PORT", packages[archive.name]))
url = f"http://127.0.0.1:{port}"
game = url + "/canyon-tavern/"
fingerprint = sha256()
with archive.open("rb") as source:
    for block in iter(lambda: source.read(1 << 20), b""):
        fingerprint.update(block)
stamp = fingerprint.hexdigest().encode("ascii")

def open_game():
    print(game, flush=True)
    if "--no-open" not in sys.argv:
        subprocess.run(["open", game], check=False)

class Handler(SimpleHTTPRequestHandler):
    extensions_map = dict(SimpleHTTPRequestHandler.extensions_map, **{".wasm": "application/wasm"})

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_GET(self):
        if self.path == "/__canyon_build":
            self.send_response(200)
            self.end_headers()
            self.wfile.write(stamp)
        else:
            super().do_GET()

def stop(*_):
    raise KeyboardInterrupt

with TemporaryDirectory(prefix="canyon-godot-h5-") as staging:
    try:
        server = ThreadingHTTPServer(("127.0.0.1", port), partial(Handler, directory=staging))
    except OSError as error:
        try:
            with urlopen(url + "/__canyon_build", timeout=2) as response:
                if response.read(65) == stamp:
                    open_game()
                    sys.exit(0)
        except (URLError, OSError):
            pass
        raise SystemExit(f"请先关闭占用 {port} 端口的旧试玩服务。 " + str(error))
    with server:
        with ZipFile(archive) as package:
            package.extractall(staging)
        signal.signal(signal.SIGTERM, stop)
        open_game()
        print("保持终端开启，按 Control+C 停止试玩服务。", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
PY
