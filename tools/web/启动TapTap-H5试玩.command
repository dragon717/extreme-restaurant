#!/bin/bash
set -eu
cd "${CANYON_H5_PACKAGE_DIR:-$(dirname "$0")}"
exec python3 - "$@" <<'PY'
from functools import partial
from hashlib import sha256
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory, gettempdir
from zipfile import ZipFile
import os
import errno
import fcntl
import signal
import subprocess
import sys
import time

packages = {
    "峡谷餐厅-Godot原版-十英雄.zip": 17625 if Path.cwd().name == "压缩版" else 17624,
    "峡谷餐厅-离线JavaScript.zip": 17627,
}
archives = [Path(name) for name in packages if Path(name).is_file()]
if len(archives) != 1:
    raise SystemExit("请将启动文件与对应的峡谷餐厅游戏 ZIP 放在同一目录，每个目录保留一个试玩包。")
archive = archives[0]
try:
    port = int(os.environ.get("CANYON_H5_PORT", packages[archive.name]))
    if not 1 <= port <= 65535:
        raise ValueError
except ValueError:
    raise SystemExit("CANYON_H5_PORT 必须是 1 到 65535 之间的整数。")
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

def listeners():
    result = subprocess.run(["/usr/sbin/lsof", "-nP", "-a", f"-iTCP:{port}",
                             "-sTCP:LISTEN", "-Fpn"], stdout=subprocess.PIPE, text=True)
    if result.returncode not in (0, 1):
        raise SystemExit(f"无法查询端口 {port} 的监听进程。")
    owners = set()
    pid = None
    for row in result.stdout.splitlines():
        if row.startswith("p"):
            pid = int(row[1:])
        elif pid and row in (f"n*:{port}", f"n127.0.0.1:{port}", f"n0.0.0.0:{port}"):
            owners.add(pid)
    return owners

def stop_listeners():
    owners = listeners()
    for sig, timeout in ((signal.SIGTERM, 4), (signal.SIGKILL, 2)):
        for pid in sorted(owners & listeners()):
            print(f"正在关闭占用端口 {port} 的监听进程 {pid}（{sig.name}）", flush=True)
            try:
                os.kill(pid, sig)
            except ProcessLookupError:
                continue
            except PermissionError:
                raise SystemExit(f"当前用户无权关闭监听进程 {pid}。")
        until = time.monotonic() + timeout
        while owners & listeners() and time.monotonic() < until:
            time.sleep(.12)
        if not owners & listeners():
            break

with TemporaryDirectory(prefix="canyon-godot-h5-") as staging:
    with ZipFile(archive) as package:
        package.getinfo("canyon-tavern/index.html")
        package.extractall(staging)
    address = ("127.0.0.1", port)
    handler = partial(Handler, directory=staging)
    # Serialize simultaneous double-clicks during the handoff, not during play.
    lock = Path(gettempdir()) / f"canyon-h5-{os.getuid()}-{port}.lock"
    with lock.open("a") as guard:
        fcntl.flock(guard, fcntl.LOCK_EX)
        try:
            server = ThreadingHTTPServer(address, handler)
        except OSError as error:
            if error.errno != errno.EADDRINUSE:
                raise
            stop_listeners()
            try:
                server = ThreadingHTTPServer(address, handler)
            except OSError as retry:
                raise SystemExit(f"无法在端口 {port} 重启试玩服务：{retry}")
        signal.signal(signal.SIGTERM, stop)
    with server:
        open_game()
        print("保持终端开启，按 Control+C 停止试玩服务。", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
PY
