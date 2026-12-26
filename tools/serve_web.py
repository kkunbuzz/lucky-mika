#!/usr/bin/env python3
"""Zero-dependency local LAN HTTP server for Lucky Mika Web Mobile builds.

Serves `dist/web/` on `0.0.0.0:8080` with exact Godot HTML5 MIME types,
HTTP Range (206 Partial Content), ETag / 304 validation, and cached gzip
compression for `.wasm`/`.js`/text assets so mobile browsers on the same Wi-Fi
load fast and pick up fresh exports immediately.

Usage:
    python3 tools/serve_web.py
    python3 tools/serve_web.py --port 8080 --dir dist/web
    python3 tools/serve_web.py --no-gzip --quiet
"""
from __future__ import annotations

import argparse
import gzip
import http.server
import ipaddress
import mimetypes
import os
import re
import signal
import socket
import subprocess
import sys
import threading
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DIR = ROOT / "dist" / "web"

EXPLICIT_MIME_TYPES: dict[str, str] = {
    ".wasm": "application/wasm",
    ".pck": "application/octet-stream",
    ".js": "application/javascript; charset=utf-8",
    ".mjs": "application/javascript; charset=utf-8",
    ".webmanifest": "application/manifest+json; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".htm": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".svg": "image/svg+xml",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".ico": "image/x-icon",
    ".ttf": "font/ttf",
    ".otf": "font/otf",
    ".woff2": "font/woff2",
}

# Compress engine WASM + scripts/text over LAN; skip `.pck`/images/audio because
# they are already compressed and streaming them raw keeps Range requests crisp.
GZIP_EXTENSIONS = {
    ".wasm",
    ".js",
    ".mjs",
    ".html",
    ".htm",
    ".css",
    ".json",
    ".webmanifest",
    ".svg",
}
GZIP_MIN_BYTES = 1024
GZIP_MAX_BYTES = 64 * 1024 * 1024  # 64 MB ceiling for in-memory gzip cache
GZIP_CACHE_MAX_ITEMS = 12


class GzipCache:
    """Thread-safe bounded cache of gzipped responses keyed by file stat."""

    def __init__(self, max_items: int = GZIP_CACHE_MAX_ITEMS) -> None:
        self._max_items = max_items
        self._lock = threading.Lock()
        self._entries: dict[Path, tuple[int, int, bytes]] = {}
        self._order: list[Path] = []

    def get_or_compress(self, path: Path, mtime_ns: int, size: int) -> bytes:
        with self._lock:
            cached = self._entries.get(path)
            if cached is not None and cached[0] == mtime_ns and cached[1] == size:
                return cached[2]
        raw = path.read_bytes()
        compressed = gzip.compress(raw, compresslevel=6)
        with self._lock:
            self._entries[path] = (mtime_ns, size, compressed)
            if path in self._order:
                self._order.remove(path)
            self._order.append(path)
            while len(self._order) > self._max_items:
                evict = self._order.pop(0)
                self._entries.pop(evict, None)
        return compressed


def detect_lan_ips() -> list[str]:
    """Best-effort detection of non-loopback LAN IPv4 addresses on macOS/Linux."""
    candidates: list[str] = []

    def _add_if_valid(addr: str) -> None:
        addr = addr.strip()
        try:
            ip = ipaddress.IPv4Address(addr)
        except ValueError:
            return
        if ip.is_loopback or ip.is_link_local or ip.is_unspecified or not ip.is_private:
            return
        if addr not in candidates:
            candidates.append(addr)

    # 1. macOS Wi-Fi / Ethernet active interfaces via ipconfig.
    for iface in ("en0", "en1", "en2"):
        try:
            out = subprocess.check_output(
                ["ipconfig", "getifaddr", iface],
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=1.5,
            )
            _add_if_valid(out)
        except Exception:
            pass

    # 2. Routing-table probe via UDP socket (sends no packets).
    for target in (("192.168.1.1", 80), ("10.0.0.1", 80), ("8.8.8.8", 80)):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            sock.connect(target)
            _add_if_valid(sock.getsockname()[0])
        except OSError:
            pass
        finally:
            sock.close()

    # 3. Parse `ifconfig` output for private LAN IPv4 addresses.
    try:
        out = subprocess.check_output(
            ["ifconfig"],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=1.5,
        )
        for match in re.finditer(r"\binet\s+(\d+\.\d+\.\d+\.\d+)\b", out):
            _add_if_valid(match.group(1))
    except Exception:
        pass

    return candidates


def parse_byte_range(header: str, file_size: int) -> tuple[int, int] | None:
    """Parse a single HTTP Range header (`bytes=start-end`)."""
    match = re.fullmatch(r"bytes=(\d*)-(\d*)", header.strip())
    if not match:
        return None
    start_str, end_str = match.groups()
    if not start_str and not end_str:
        return None
    if start_str:
        start = int(start_str)
        end = int(end_str) if end_str else file_size - 1
    else:
        suffix = int(end_str)
        if suffix <= 0:
            return None
        start = max(0, file_size - suffix)
        end = file_size - 1
    if start >= file_size or start > end:
        return None
    return start, min(end, file_size - 1)


def guess_content_type(path: Path) -> str:
    ext = path.suffix.lower()
    if ext in EXPLICIT_MIME_TYPES:
        return EXPLICIT_MIME_TYPES[ext]
    guessed, _ = mimetypes.guess_type(str(path))
    return guessed or "application/octet-stream"


def make_handler(
    serve_dir: Path,
    enable_gzip: bool,
    coop_coep: bool,
    quiet: bool,
) -> type[http.server.BaseHTTPRequestHandler]:
    root_resolved = serve_dir.resolve()
    gzip_cache = GzipCache()

    class LuckyMikaWebHandler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, format: str, *args: object) -> None:
            if not quiet:
                super().log_message(format, *args)

        def _send_common_headers(self, content_type: str, etag: str) -> None:
            self.send_header("Content-Type", content_type)
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("ETag", etag)
            self.send_header("X-Content-Type-Options", "nosniff")
            if coop_coep:
                self.send_header("Cross-Origin-Opener-Policy", "same-origin")
                self.send_header("Cross-Origin-Embedder-Policy", "require-corp")

        def _resolve_target(self) -> Path | None:
            parsed = urllib.parse.urlsplit(self.path)
            rel_raw = urllib.parse.unquote(parsed.path).lstrip("/")
            if not rel_raw:
                rel_raw = "index.html"
            candidate = (root_resolved / rel_raw).resolve()
            try:
                candidate.relative_to(root_resolved)
            except ValueError:
                return None
            if candidate.is_dir():
                candidate = (candidate / "index.html").resolve()
                try:
                    candidate.relative_to(root_resolved)
                except ValueError:
                    return None
            return candidate

        def _serve(self, head_only: bool) -> None:
            target = self._resolve_target()
            if target is None:
                self.send_error(403, "Forbidden")
                return
            if not target.is_file():
                self.send_error(404, "File not found")
                return

            st = target.stat()
            file_size = st.st_size
            etag = f'"{st.st_mtime_ns:x}-{file_size:x}"'
            content_type = guess_content_type(target)

            # Fast 304 validation so mobile reloads skip unchanged .pck/.wasm files.
            if_none_match = self.headers.get("If-None-Match")
            if if_none_match and etag in if_none_match:
                self.send_response(304)
                self._send_common_headers(content_type, etag)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return

            range_header = self.headers.get("Range")
            if range_header:
                parsed_range = parse_byte_range(range_header, file_size)
                if parsed_range is None:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{file_size}")
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                start, end = parsed_range
                length = end - start + 1
                self.send_response(206)
                self._send_common_headers(content_type, etag)
                self.send_header("Content-Range", f"bytes {start}-{end}/{file_size}")
                self.send_header("Content-Length", str(length))
                self.end_headers()
                if head_only:
                    return
                self._stream_file_slice(target, start, length)
                return

            accept_encoding = self.headers.get("Accept-Encoding", "")
            can_gzip = (
                enable_gzip
                and "gzip" in accept_encoding.lower()
                and target.suffix.lower() in GZIP_EXTENSIONS
                and GZIP_MIN_BYTES <= file_size <= GZIP_MAX_BYTES
            )
            if can_gzip:
                payload = gzip_cache.get_or_compress(target, st.st_mtime_ns, file_size)
                self.send_response(200)
                self._send_common_headers(content_type, etag)
                self.send_header("Content-Encoding", "gzip")
                self.send_header("Vary", "Accept-Encoding")
                self.send_header("Content-Length", str(len(payload)))
                self.end_headers()
                if not head_only:
                    self.wfile.write(payload)
                return

            self.send_response(200)
            self._send_common_headers(content_type, etag)
            self.send_header("Content-Length", str(file_size))
            self.end_headers()
            if not head_only:
                self._stream_file_slice(target, 0, file_size)

        def _stream_file_slice(self, path: Path, offset: int, length: int) -> None:
            chunk_size = 64 * 1024
            remaining = length
            with path.open("rb") as handle:
                if offset > 0:
                    handle.seek(offset)
                while remaining > 0:
                    chunk = handle.read(min(chunk_size, remaining))
                    if not chunk:
                        break
                    try:
                        self.wfile.write(chunk)
                    except (BrokenPipeError, ConnectionResetError):
                        break
                    remaining -= len(chunk)

        def do_GET(self) -> None:  # noqa: N802
            self._serve(head_only=False)

        def do_HEAD(self) -> None:  # noqa: N802
            self._serve(head_only=True)

    return LuckyMikaWebHandler


class ReusableThreadingHTTPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True


def print_banner(serve_dir: Path, host: str, port: int, enable_gzip: bool, coop_coep: bool) -> None:
    lan_ips = detect_lan_ips()
    primary_ip = lan_ips[0] if lan_ips else "<你的Mac局域网IP>"

    print("=" * 64)
    print("  幸运米卡 · Lucky Mika 本地局域网 Web 游玩服务器")
    print("=" * 64)
    print(f"  资源目录 : {serve_dir}")
    print(f"  监听地址 : http://{host}:{port}")
    print(f"  传输优化 : Range=ON | ETag=ON | Gzip={'ON' if enable_gzip else 'OFF'} | COOP/COEP={'ON' if coop_coep else 'OFF'}")
    print("-" * 64)
    print(f"  手机同 Wi-Fi 打开 : http://{primary_ip}:{port}/")
    for extra_ip in lan_ips[1:]:
        print(f"  备选局域网地址    : http://{extra_ip}:{port}/")
    print(f"  电脑模拟触屏测试  : http://127.0.0.1:{port}/?touch=1")
    print(f"  电脑常规浏览测试  : http://127.0.0.1:{port}/")
    print("-" * 64)
    print("  手机游玩步骤：")
    print("    1. 确认手机与当前 Mac 连接在同一个 Wi-Fi 局域网；")
    print("    2. 手机 Safari / Chrome 输入上方局域网地址（无需 HTTPS）；")
    print("    3. 建议横屏游玩，进入画面后点按屏幕即可解锁游戏声音；")
    print("    4. 若手机打不开，请在 Mac「系统设置 → 网络 → 防火墙」放行 Python。")
    print("  按 Ctrl+C 即可安全停止服务器。")
    if not (serve_dir / "index.html").is_file():
        print("-" * 64)
        print("  [提示] 目录中暂未找到 index.html，请先执行 Web 导出：")
        print('    "$HOME/Downloads/Godot.app/Contents/MacOS/Godot" --headless --path . --export-release "Web Mobile" dist/web/index.html')
    print("=" * 64, flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Serve Lucky Mika Web export over local LAN.")
    parser.add_argument("--host", default="0.0.0.0", help="Bind address (default: 0.0.0.0)")
    parser.add_argument("--port", type=int, default=8080, help="TCP port (default: 8080)")
    parser.add_argument("--dir", dest="directory", default=str(DEFAULT_DIR), help="Directory to serve (default: dist/web)")
    parser.add_argument("--no-gzip", action="store_true", help="Disable gzip compression for .wasm/.js/text")
    parser.add_argument("--coop-coep", action="store_true", help="Send COOP/COEP headers (for threaded Web exports)")
    parser.add_argument("--quiet", action="store_true", help="Suppress per-request access logs")
    args = parser.parse_args()

    serve_dir = Path(args.directory).expanduser()
    if not serve_dir.is_absolute():
        serve_dir = (Path.cwd() / serve_dir).resolve()
    if not serve_dir.exists() or not serve_dir.is_dir():
        print(f"ERROR: serve directory does not exist: {serve_dir}", file=sys.stderr)
        print('Hint: export first with Godot --headless --path . --export-release "Web Mobile" dist/web/index.html', file=sys.stderr)
        return 2

    handler = make_handler(
        serve_dir=serve_dir,
        enable_gzip=not args.no_gzip,
        coop_coep=args.coop_coep,
        quiet=args.quiet,
    )
    server = ReusableThreadingHTTPServer((args.host, args.port), handler)

    def _handle_sigterm(_signum: int, _frame: object) -> None:
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, _handle_sigterm)
    print_banner(serve_dir, args.host, args.port, not args.no_gzip, args.coop_coep)

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n服务器已停止。")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
