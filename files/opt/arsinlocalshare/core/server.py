"""Multi-threaded HTTP server for LanShare Pro.

Supports:
- PBKDF2 login + HttpOnly session cookies + per-IP rate limiting + signed media tokens (for VLC/MX Player)
- Full RFC 7233 HTTP Range (206 Partial Content) video & audio streaming
- Auto-detected .srt -> WebVTT subtitle conversion (UTF-8 & Windows-1256 Persian)
- Streaming raw binary uploads (handles multi-GB files with constant ~256KB RAM)
- On-the-fly ZIP downloads for folders and multi-selected files
- Image thumbnail caching via Pillow (optional)
- File CRUD: mkdir, rename, move/copy, delete, text/code editor save, recursive search
- LAN Shared Clipboard & real-time activity log
"""

from __future__ import annotations

import collections
import hashlib
import hmac
import io
import json
import mimetypes
import os
import re
import secrets
import shutil
import tempfile
import threading
import time
import urllib.parse
import zipfile
from datetime import datetime
from http import HTTPStatus
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any, Callable, Deque, Dict, List, Optional, Tuple

from core.config import APP_NAME, APP_VERSION, BASE_DIR, ConfigManager, get_lan_ips, verify_password
from core.qr_mini import make_qr_svg

try:
    from PIL import Image, ImageOps

    HAS_PIL = True
except Exception:
    HAS_PIL = False

# Register extra modern media MIME types
mimetypes.init()
for _ext, _mime in {
    ".mkv": "video/x-matroska",
    ".mp4": "video/mp4",
    ".m4v": "video/mp4",
    ".webm": "video/webm",
    ".mov": "video/quicktime",
    ".avi": "video/x-msvideo",
    ".ts": "video/mp2t",
    ".mp3": "audio/mpeg",
    ".m4a": "audio/mp4",
    ".flac": "audio/flac",
    ".ogg": "audio/ogg",
    ".opus": "audio/opus",
    ".wav": "audio/wav",
    ".webp": "image/webp",
    ".avif": "image/avif",
    ".svg": "image/svg+xml",
    ".vtt": "text/vtt; charset=utf-8",
    ".srt": "text/plain; charset=utf-8",
    ".md": "text/markdown; charset=utf-8",
    ".json": "application/json; charset=utf-8",
}.items():
    mimetypes.add_type(_mime, _ext)

VIDEO_EXTS = {".mp4", ".m4v", ".webm", ".mkv", ".mov", ".avi", ".ogv", ".ts", ".3gp"}
AUDIO_EXTS = {".mp3", ".m4a", ".wav", ".ogg", ".opus", ".flac", ".aac", ".wma"}
IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".gif", ".webp", ".bmp", ".svg", ".ico", ".avif"}
TEXT_EXTS = {
    ".txt", ".md", ".py", ".js", ".ts", ".jsx", ".tsx", ".html", ".htm", ".css",
    ".json", ".xml", ".yaml", ".yml", ".ini", ".cfg", ".conf", ".log", ".csv",
    ".sh", ".bat", ".ps1", ".c", ".cpp", ".h", ".java", ".go", ".rs", ".sql",
    ".env", ".srt", ".vtt",
}
PDF_EXTS = {".pdf"}

CHUNK_SIZE = 256 * 1024  # 256 KB streaming chunks
SESSION_TTL = 24 * 3600  # 24 hours
MEDIA_TOKEN_TTL = 6 * 3600  # 6 hours for external players (VLC / MX Player)


def classify_file(name: str, is_dir: bool) -> str:
    if is_dir:
        return "folder"
    ext = Path(name).suffix.lower()
    if ext in VIDEO_EXTS:
        return "video"
    if ext in AUDIO_EXTS:
        return "audio"
    if ext in IMAGE_EXTS:
        return "image"
    if ext in PDF_EXTS:
        return "pdf"
    if ext in TEXT_EXTS:
        return "text"
    if ext in {".zip", ".rar", ".7z", ".tar", ".gz", ".bz2", ".xz"}:
        return "archive"
    return "file"


def srt_to_vtt(raw_bytes: bytes) -> str:
    """Convert .srt bytes (UTF-8 or Windows-1256 Persian) to WebVTT string."""
    text = None
    for enc in ("utf-8-sig", "utf-8", "cp1256", "latin-1"):
        try:
            text = raw_bytes.decode(enc)
            break
        except Exception:
            continue
    if text is None:
        text = raw_bytes.decode("utf-8", errors="replace")
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    # Convert SRT timestamp commas to VTT dots: 00:01:23,456 -> 00:01:23.456
    text = re.sub(r"(\d{2}:\d{2}:\d{2}),(\d{3})", r"\1.\2", text)
    return "WEBVTT\n\n" + text.strip() + "\n"


def sanitize_filename(name: str) -> str:
    """Prevent path separators or null bytes in a single filename component."""
    name = name.strip().replace("\x00", "")
    if not name or name in (".", "..") or "/" in name or "\\" in name:
        raise ValueError("Invalid file or folder name")
    return name


class ServerState:
    """Shared runtime state across all HTTP request threads."""

    def __init__(
        self,
        config: ConfigManager,
        on_log: Optional[Callable[[Dict[str, Any]], None]] = None,
    ) -> None:
        self.config = config
        self.on_log = on_log
        self._lock = threading.RLock()
        self.sessions: Dict[str, Dict[str, Any]] = {}
        self.login_failures: Dict[str, List[float]] = {}
        self.logs: Deque[Dict[str, Any]] = collections.deque(maxlen=300)
        self.clipboard: Deque[Dict[str, Any]] = collections.deque(maxlen=50)
        self.thumb_cache: collections.OrderedDict[str, bytes] = collections.OrderedDict()
        self.stats = {"bytes_sent": 0, "bytes_received": 0, "requests": 0}
        self.web_index_path = BASE_DIR / "web" / "index.html"

    def log(self, action: str, user: str, ip: str, detail: str = "") -> None:
        entry = {
            "time": datetime.now().strftime("%H:%M:%S"),
            "ts": time.time(),
            "action": action,
            "user": user,
            "ip": ip,
            "detail": detail,
        }
        with self._lock:
            self.logs.appendleft(entry)
        if self.on_log:
            try:
                self.on_log(entry)
            except Exception:
                pass

    def add_bytes(self, sent: int = 0, received: int = 0) -> None:
        with self._lock:
            self.stats["bytes_sent"] += sent
            self.stats["bytes_received"] += received
            self.stats["requests"] += 1

    # --- Sessions ---
    def create_session(self, user: Dict[str, Any], ip: str) -> str:
        token = secrets.token_urlsafe(32)
        now = time.time()
        with self._lock:
            self.sessions[token] = {
                "id": token[:10],
                "username": user["username"],
                "role": user["role"],
                "can_write": user["can_write"],
                "ip": ip,
                "login_at": int(now),
                "last_seen": int(now),
                "expires": now + SESSION_TTL,
            }
        return token

    def get_session(self, token: Optional[str]) -> Optional[Dict[str, Any]]:
        if not token:
            return None
        now = time.time()
        with self._lock:
            sess = self.sessions.get(token)
            if not sess:
                return None
            if sess["expires"] < now:
                self.sessions.pop(token, None)
                return None
            if sess["role"] == "guest":
                if not self.config.get_options().get("guest_enabled", True):
                    self.sessions.pop(token, None)
                    return None
                sess["last_seen"] = int(now)
                sess["expires"] = now + SESSION_TTL
                return dict(sess)
            users = {u["username"].lower(): u for u in self.config.list_users()}
            u = users.get(sess["username"].lower())
            if not u:
                self.sessions.pop(token, None)
                return None
            sess["role"] = u["role"]
            sess["can_write"] = u["can_write"]
            sess["last_seen"] = int(now)
            sess["expires"] = now + SESSION_TTL
            return dict(sess)

    def list_sessions(self) -> List[Dict[str, Any]]:
        now = time.time()
        with self._lock:
            out = []
            for tok, s in list(self.sessions.items()):
                if s["expires"] < now:
                    self.sessions.pop(tok, None)
                    continue
                out.append(
                    {
                        "id": s.get("id", tok[:10]),
                        "username": s["username"],
                        "role": s["role"],
                        "ip": s["ip"],
                        "login_at": s.get("login_at", 0),
                        "last_seen": s.get("last_seen", 0),
                    }
                )
            return out

    def kick_session(self, sess_id: str) -> bool:
        with self._lock:
            for tok, s in list(self.sessions.items()):
                if s.get("id", tok[:10]) == sess_id:
                    self.sessions.pop(tok, None)
                    return True
            return False

    def delete_session(self, token: Optional[str]) -> None:
        if token:
            with self._lock:
                self.sessions.pop(token, None)

    def check_rate_limit(self, ip: str) -> bool:
        """Return True if allowed, False if rate-limited."""
        now = time.time()
        window = 300.0
        with self._lock:
            hist = [t for t in self.login_failures.get(ip, []) if now - t < window]
            self.login_failures[ip] = hist
            return len(hist) < 10

    def record_login_failure(self, ip: str) -> None:
        with self._lock:
            self.login_failures.setdefault(ip, []).append(time.time())

    # --- Signed media tokens (for VLC / MX Player direct streaming) ---
    def make_media_token(self, share_id: str, rel_path: str, username: str) -> str:
        exp = int(time.time()) + MEDIA_TOKEN_TTL
        payload = f"{share_id}|{rel_path}|{username}|{exp}"
        sig = hmac.new(
            self.config.secret_key.encode("utf-8"),
            payload.encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()[:24]
        return f"{exp}.{sig}"

    def verify_media_token(self, token: str, share_id: str, rel_path: str) -> bool:
        try:
            exp_s, sig = token.split(".", 1)
            exp = int(exp_s)
            if exp < int(time.time()):
                return False
            # Verify against any valid user (or wildcard check)
            for u in self.config.list_users():
                payload = f"{share_id}|{rel_path}|{u['username']}|{exp}"
                expected = hmac.new(
                    self.config.secret_key.encode("utf-8"),
                    payload.encode("utf-8"),
                    hashlib.sha256,
                ).hexdigest()[:24]
                if hmac.compare_digest(sig, expected):
                    return True
            return False
        except Exception:
            return False

    # --- Path resolution with strict traversal protection ---
    def resolve_path(
        self, share_id: str, rel_path: str = "", user: Optional[Dict[str, Any]] = None
    ) -> Tuple[Dict[str, Any], Path, Path]:
        if user and user.get("role") == "guest" and share_id not in ("guest_main", "guest_temp"):
            raise PermissionError("دسترسی مهمان فقط به پوشه مهمان و داده‌های موقت مجاز است")
        share = self.config.get_share(share_id)
        if not share:
            raise FileNotFoundError("Shared folder not found")
        root = Path(share["path"]).resolve()
        if not root.exists():
            raise FileNotFoundError("Shared folder no longer exists on disk")
        clean_rel = rel_path.replace("\\", "/").lstrip("/")
        if clean_rel:
            parts = [p for p in clean_rel.split("/") if p not in ("", ".")]
            if any(p == ".." for p in parts):
                raise PermissionError("Path traversal blocked")
            target = (root / Path(*parts)).resolve()
        else:
            target = root
        if not target.is_relative_to(root):
            raise PermissionError("Path outside shared folder")
        return share, root, target

    def can_write(self, user: Dict[str, Any], share: Dict[str, Any]) -> bool:
        if self.config.get_options().get("read_only_lock", False):
            return False
        if user.get("role") == "guest":
            return share.get("id") in ("guest_main", "guest_temp") and bool(share.get("writable", False))
        if user.get("role") == "admin":
            return bool(share.get("writable", True))
        return bool(user.get("can_write", False)) and bool(share.get("writable", True))

    # --- Thumbnail cache ---
    def get_thumbnail(self, file_path: Path) -> Optional[bytes]:
        if not HAS_PIL:
            return None
        try:
            st = file_path.stat()
            key = f"{file_path}|{st.st_mtime_ns}|{st.st_size}"
            with self._lock:
                if key in self.thumb_cache:
                    self.thumb_cache.move_to_end(key)
                    return self.thumb_cache[key]
            with Image.open(file_path) as img:
                img = ImageOps.exif_transpose(img)
                img.thumbnail((320, 320))
                if img.mode not in ("RGB", "L"):
                    img = img.convert("RGB")
                buf = io.BytesIO()
                img.save(buf, format="JPEG", quality=78, optimize=True)
                data = buf.getvalue()
            with self._lock:
                self.thumb_cache[key] = data
                while len(self.thumb_cache) > 200:
                    self.thumb_cache.popitem(last=False)
            return data
        except Exception:
            return None


class LanShareHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = f"{APP_NAME}/{APP_VERSION}"

    @property
    def state(self) -> ServerState:
        return self.server.state  # type: ignore[attr-defined]

    def log_message(self, format: str, *args: Any) -> None:
        # Suppress noisy stderr logging; we use our structured activity log.
        return

    # --- Helpers ---
    def _client_ip(self) -> str:
        return self.client_address[0] if self.client_address else "unknown"

    def _get_session_token(self) -> Optional[str]:
        cookie_hdr = self.headers.get("Cookie")
        if cookie_hdr:
            c = SimpleCookie()
            try:
                c.load(cookie_hdr)
                if "lanshare_session" in c:
                    return c["lanshare_session"].value
            except Exception:
                pass
        return None

    def _current_user(self) -> Optional[Dict[str, Any]]:
        return self.state.get_session(self._get_session_token())

    def _send_json(
        self,
        payload: Any,
        status: int = 200,
        extra_headers: Optional[Dict[str, str]] = None,
    ) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)
        self.state.add_bytes(sent=len(body))

    def _send_bytes(
        self,
        data: bytes,
        content_type: str,
        status: int = 200,
        extra_headers: Optional[Dict[str, str]] = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)
        self.state.add_bytes(sent=len(data))

    def _redirect(self, location: str, extra_headers: Optional[Dict[str, str]] = None) -> None:
        self.send_response(302)
        self.send_header("Location", location)
        self.send_header("Content-Length", "0")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()

    def _read_form_body(self, max_bytes: int = 10 * 1024 * 1024) -> Dict[str, str]:
        length = int(self.headers.get("Content-Length", "0") or "0")
        if length <= 0:
            return {}
        if length > max_bytes:
            raise ValueError("Request body too large")
        raw = self.rfile.read(length)
        self.state.add_bytes(received=len(raw))
        parsed = urllib.parse.parse_qs(raw.decode("utf-8", errors="replace"), keep_blank_values=True)
        return {k: v[0] for k, v in parsed.items()}

    def _read_json_body(self, max_bytes: int = 10 * 1024 * 1024) -> Dict[str, Any]:
        length = int(self.headers.get("Content-Length", "0") or "0")
        if length <= 0:
            return {}
        if length > max_bytes:
            raise ValueError("Request body too large")
        raw = self.rfile.read(length)
        self.state.add_bytes(received=len(raw))
        return json.loads(raw.decode("utf-8"))

    def _require_auth(self) -> Optional[Dict[str, Any]]:
        user = self._current_user()
        if not user:
            self._send_json({"error": "Authentication required"}, status=401)
            return None
        return user

    def _require_admin(self) -> Optional[Dict[str, Any]]:
        user = self._require_auth()
        if not user:
            return None
        if user.get("role") != "admin":
            self._send_json({"error": "Admin access required"}, status=403)
            return None
        return user

    # --- Routing ---
    def do_HEAD(self) -> None:
        parsed = urllib.parse.urlsplit(self.path)
        if parsed.path in ("/api/stream", "/api/download"):
            self._handle_file_transfer(parsed, head_only=True)
            return
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self) -> None:
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path
        qs = urllib.parse.parse_qs(parsed.query)

        try:
            if path.startswith("/s/"):
                self._handle_public_share_link(path[3:].strip("/"), qs, is_post=False)
                return

            if path == "/retro" or path.startswith("/retro/"):
                self._handle_retro_get(path, qs)
                return

            if path in ("/", "/index.html"):
                html = self.state.web_index_path.read_bytes()
                self._send_bytes(
                    html,
                    "text/html; charset=utf-8",
                    extra_headers={"Cache-Control": "no-cache"},
                )
                return

            if path == "/manifest.json":
                manifest = {
                    "name": self.state.config.server_name,
                    "short_name": self.state.config.server_name[:16],
                    "description": "اشتراک‌گذاری و استریم فایل تحت شبکه محلی",
                    "start_url": "/",
                    "display": "standalone",
                    "background_color": "#0b1120",
                    "theme_color": "#0f172a",
                    "orientation": "any",
                    "icons": [
                        {"src": "/assets/icon-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any maskable"},
                        {"src": "/assets/icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any maskable"},
                    ],
                }
                self._send_json(manifest)
                return

            if path == "/sw.js":
                sw_code = (
                    "self.addEventListener('install', () => self.skipWaiting());\n"
                    "self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));\n"
                    "self.addEventListener('fetch', () => {});\n"
                ).encode("utf-8")
                self._send_bytes(sw_code, "application/javascript; charset=utf-8", extra_headers={"Cache-Control": "no-cache"})
                return

            if path.startswith("/assets/"):
                fname = sanitize_filename(path[len("/assets/"):])
                asset_file = (BASE_DIR / "assets" / fname).resolve()
                if not asset_file.is_relative_to(BASE_DIR / "assets") or not asset_file.is_file():
                    self._send_json({"error": "Asset not found"}, status=404)
                    return
                mime, _ = mimetypes.guess_type(asset_file.name)
                self._send_bytes(asset_file.read_bytes(), mime or "application/octet-stream", extra_headers={"Cache-Control": "public, max-age=86400"})
                return

            if path == "/api/me":
                user = self._current_user()
                self._send_json(
                    {
                        "authenticated": user is not None,
                        "user": user,
                        "server_name": self.state.config.server_name,
                        "version": APP_VERSION,
                        "options": self.state.config.get_options(),
                        "urls": self.state.config.get_lan_urls(),
                        "has_thumbnails": HAS_PIL,
                    }
                )
                return

            if path == "/api/qr.svg":
                if not self._require_auth():
                    return
                urls = self.state.config.get_lan_urls()
                url = qs.get("url", [urls[0]])[0]
                svg = make_qr_svg(url, module_px=6).encode("utf-8")
                self._send_bytes(svg, "image/svg+xml; charset=utf-8")
                return

            if path == "/api/shares":
                user = self._require_auth()
                if not user:
                    return
                shares = []
                raw_shares = (
                    self.state.config.list_guest_shares()
                    if user.get("role") == "guest"
                    else self.state.config.list_shares()
                )
                for s in raw_shares:
                    p = Path(s["path"])
                    exists = p.exists() and p.is_dir()
                    usage = None
                    if exists:
                        try:
                            du = shutil.disk_usage(p)
                            usage = {"total": du.total, "used": du.used, "free": du.free}
                        except Exception:
                            pass
                    shares.append(
                        {
                            "id": s["id"],
                            "name": s["name"],
                            "writable": self.state.can_write(user, s),
                            "share_writable": bool(s.get("writable", True)),
                            "exists": exists,
                            "disk": usage,
                        }
                    )
                self._send_json({"shares": shares})
                return

            if path == "/api/list":
                user = self._require_auth()
                if not user:
                    return
                share_id = qs.get("share", [""])[0]
                rel_path = qs.get("path", [""])[0]
                sort_by = qs.get("sort", ["name"])[0]
                order = qs.get("order", ["asc"])[0]
                self._handle_list(user, share_id, rel_path, sort_by, order)
                return

            if path == "/api/search":
                user = self._require_auth()
                if not user:
                    return
                query = qs.get("q", [""])[0].strip().lower()
                share_id = qs.get("share", [""])[0]
                ftype = qs.get("type", ["all"])[0]
                self._handle_search(user, query, share_id, ftype)
                return

            if path in ("/api/stream", "/api/download"):
                self._handle_file_transfer(
                    parsed, force_download=(path == "/api/download")
                )
                return

            if path == "/api/subtitle":
                self._handle_subtitle(parsed)
                return

            if path == "/api/thumb":
                user = self._require_auth()
                if not user:
                    return
                share_id = qs.get("share", [""])[0]
                rel_path = qs.get("path", [""])[0]
                self._handle_thumb(share_id, rel_path)
                return

            if path == "/api/text":
                user = self._require_auth()
                if not user:
                    return
                share_id = qs.get("share", [""])[0]
                rel_path = qs.get("path", [""])[0]
                self._handle_read_text(share_id, rel_path)
                return

            if path == "/api/media_token":
                user = self._require_auth()
                if not user:
                    return
                share_id = qs.get("share", [""])[0]
                rel_path = qs.get("path", [""])[0]
                # Validate file exists
                self.state.resolve_path(share_id, rel_path)
                mt = self.state.make_media_token(share_id, rel_path, user["username"])
                host_hdr = self.headers.get("Host") or f"{self.state.config.get_active_ips()[0]}:{self.state.config.port}"
                q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "mt": mt})
                self._send_json(
                    {
                        "token": mt,
                        "stream_url": f"http://{host_hdr}/api/stream?{q}",
                        "download_url": f"http://{host_hdr}/api/download?{q}",
                    }
                )
                return

            if path == "/api/zip":
                user = self._require_auth()
                if not user:
                    return
                share_id = qs.get("share", [""])[0]
                rel_path = qs.get("path", [""])[0]
                self._handle_zip_download(user, share_id, [rel_path])
                return

            if path == "/api/clipboard":
                user = self._require_auth()
                if not user:
                    return
                with self.state._lock:
                    items = list(self.state.clipboard)
                self._send_json({"items": items})
                return

            if path == "/api/info":
                user = self._require_auth()
                if not user:
                    return
                share_id = qs.get("share", [""])[0]
                rel_path = qs.get("path", [""])[0]
                self._handle_file_info(share_id, rel_path)
                return

            if path == "/api/share_links":
                user = self._require_auth()
                if not user:
                    return
                links = self.state.config.list_share_links()
                if user.get("role") != "admin":
                    links = [x for x in links if x.get("created_by") == user["username"]]
                host_hdr = self.headers.get("Host") or f"{self.state.config.get_active_ips()[0]}:{self.state.config.port}"
                for lk in links:
                    lk["url"] = f"http://{host_hdr}/s/{lk['code']}"
                self._send_json({"links": links})
                return

            if path == "/api/trash":
                user = self._require_auth()
                if not user:
                    return
                self._handle_list_trash(user)
                return

            # Admin read endpoints
            if path == "/api/admin/overview":
                if not self._require_admin():
                    return
                with self.state._lock:
                    logs = list(self.state.logs)[:80]
                    stats = dict(self.state.stats)
                self._send_json(
                    {
                        "shares": self.state.config.list_shares(),
                        "users": self.state.config.list_users(),
                        "sessions": self.state.list_sessions(),
                        "options": self.state.config.get_options(),
                        "logs": logs,
                        "stats": stats,
                        "port": self.state.config.port,
                        "urls": self.state.config.get_lan_urls(),
                    }
                )
                return

            self._send_json({"error": "Not found"}, status=404)
        except PermissionError as e:
            self._send_json({"error": str(e)}, status=403)
        except FileNotFoundError as e:
            self._send_json({"error": str(e)}, status=404)
        except ValueError as e:
            self._send_json({"error": str(e)}, status=400)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass
        except Exception as e:
            self._send_json({"error": f"Server error: {e}"}, status=500)

    def do_POST(self) -> None:
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path

        try:
            if path.startswith("/s/"):
                self._handle_public_share_link(path[3:].strip("/"), urllib.parse.parse_qs(parsed.query), is_post=True)
                return

            if path.startswith("/retro/"):
                self._handle_retro_post(path, urllib.parse.parse_qs(parsed.query))
                return

            if path == "/api/login":
                ip = self._client_ip()
                if not self.state.check_rate_limit(ip):
                    self._send_json(
                        {"error": "تعداد تلاش‌های ناموفق زیاد است. چند دقیقه صبر کنید."},
                        status=429,
                    )
                    return
                body = self._read_json_body()
                username = str(body.get("username", "")).strip()
                password = str(body.get("password", ""))
                user = self.state.config.authenticate(username, password)
                if not user:
                    self.state.record_login_failure(ip)
                    self.state.log("LOGIN_FAIL", username or "?", ip, "Invalid credentials")
                    self._send_json({"error": "نام کاربری یا کلمه عبور اشتباه است"}, status=401)
                    return
                token = self.state.create_session(user, ip)
                self.state.log("LOGIN", user["username"], ip, "Logged in")
                cookie = f"lanshare_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age={SESSION_TTL}"
                self._send_json(
                    {"ok": True, "user": user},
                    extra_headers={"Set-Cookie": cookie},
                )
                return

            if path == "/api/guest_login":
                if not self.state.config.get_options().get("guest_enabled", True):
                    self._send_json({"error": "ورود مهمان توسط مدیر غیرفعال شده است"}, status=403)
                    return
                ip = self._client_ip()
                guest_user = {"username": "مهمان (Guest)", "role": "guest", "can_write": True}
                token = self.state.create_session(guest_user, ip)
                self.state.log("GUEST_LOGIN", "guest", ip, "Guest session started")
                cookie = f"lanshare_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age={SESSION_TTL}"
                self._send_json({"ok": True, "user": guest_user}, extra_headers={"Set-Cookie": cookie})
                return

            if path == "/api/logout":
                user = self._current_user()
                self.state.delete_session(self._get_session_token())
                if user:
                    self.state.log("LOGOUT", user["username"], self._client_ip())
                cookie = "lanshare_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0"
                self._send_json({"ok": True}, extra_headers={"Set-Cookie": cookie})
                return

            if path == "/api/upload":
                user = self._require_auth()
                if not user:
                    return
                self._handle_upload(user)
                return

            if path == "/api/mkdir":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                rel_path = str(body.get("path", ""))
                name = sanitize_filename(str(body.get("name", "")))
                share, _root, parent = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share):
                    raise PermissionError("Write access denied for this folder")
                new_dir = parent / name
                new_dir.mkdir(parents=False, exist_ok=False)
                self.state.log("MKDIR", user["username"], self._client_ip(), f"{share['name']}/{rel_path}/{name}")
                self._send_json({"ok": True})
                return

            if path == "/api/rename":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                rel_path = str(body.get("path", ""))
                new_name = sanitize_filename(str(body.get("new_name", "")))
                share, root, target = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share):
                    raise PermissionError("Write access denied")
                if target == root:
                    raise PermissionError("Cannot rename root share")
                dest = (target.parent / new_name).resolve()
                if not dest.is_relative_to(root):
                    raise PermissionError("Invalid destination")
                if dest.exists():
                    raise ValueError("A file or folder with that name already exists")
                target.rename(dest)
                self.state.log("RENAME", user["username"], self._client_ip(), f"{target.name} -> {new_name}")
                self._send_json({"ok": True})
                return

            if path == "/api/delete":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                paths = body.get("paths", [])
                permanent = bool(body.get("permanent", False))
                if not isinstance(paths, list) or not paths:
                    raise ValueError("No paths specified")
                use_trash = self.state.config.get_options().get("use_trash", True) and not permanent
                deleted = 0
                for rel in paths:
                    share, root, target = self.state.resolve_path(share_id, str(rel))
                    if not self.state.can_write(user, share):
                        raise PermissionError("Write access denied")
                    if target == root:
                        raise PermissionError("Cannot delete root share")
                    if use_trash and target.exists():
                        trash_dir = root / ".arsin_trash"
                        trash_dir.mkdir(exist_ok=True)
                        stamp = f"{int(time.time())}_{secrets.token_hex(2)}_{target.name}"
                        shutil.move(str(target), str(trash_dir / stamp))
                    elif target.is_dir():
                        shutil.rmtree(target)
                    elif target.exists():
                        target.unlink()
                    deleted += 1
                    self.state.log("TRASH" if use_trash else "DELETE", user["username"], self._client_ip(), f"{share['name']}/{rel}")
                self._send_json({"ok": True, "deleted": deleted, "trashed": use_trash})
                return

            if path == "/api/unzip":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                rel_path = str(body.get("path", ""))
                share, root, target = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share):
                    raise PermissionError("Write access denied")
                if not target.is_file() or target.suffix.lower() != ".zip":
                    raise ValueError("فقط فایل‌های ZIP قابل استخراج هستند")
                dest_dir = (target.parent / target.stem).resolve()
                if not dest_dir.is_relative_to(root):
                    raise PermissionError("Invalid destination")
                dest_dir.mkdir(exist_ok=True)
                extracted = 0
                with zipfile.ZipFile(target, "r") as zf:
                    for member in zf.infolist():
                        out_p = (dest_dir / member.filename).resolve()
                        if not out_p.is_relative_to(dest_dir):
                            raise PermissionError("Zip-Slip path traversal blocked")
                        if member.is_dir():
                            out_p.mkdir(parents=True, exist_ok=True)
                        else:
                            out_p.parent.mkdir(parents=True, exist_ok=True)
                            with zf.open(member, "r") as src_f, open(out_p, "wb") as dst_f:
                                shutil.copyfileobj(src_f, dst_f, length=CHUNK_SIZE)
                            extracted += 1
                self.state.log("UNZIP", user["username"], self._client_ip(), f"{target.name} ({extracted} files)")
                self._send_json({"ok": True, "extracted": extracted, "folder": dest_dir.name})
                return

            if path == "/api/share_links":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                rel_path = str(body.get("path", ""))
                hours = int(body.get("hours", 24) or 24)
                max_dl = int(body.get("max_downloads", 0) or 0)
                pin = str(body.get("pin", "") or "")
                _share, _root, target = self.state.resolve_path(share_id, rel_path)
                if not target.exists():
                    raise FileNotFoundError("Target not found")
                lk = self.state.config.create_share_link(
                    share_id, rel_path, target.name, target.is_dir(),
                    user["username"], hours=hours, max_downloads=max_dl, pin=pin,
                )
                host_hdr = self.headers.get("Host") or f"{self.state.config.get_active_ips()[0]}:{self.state.config.port}"
                lk["url"] = f"http://{host_hdr}/s/{lk['code']}"
                self.state.log("SHARE_LINK", user["username"], self._client_ip(), f"/s/{lk['code']} -> {target.name}")
                self._send_json({"ok": True, "link": lk})
                return

            if path == "/api/trash/restore":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                trash_name = sanitize_filename(str(body.get("trash_name", "")))
                share, root, _ = self.state.resolve_path(share_id, "")
                if not self.state.can_write(user, share):
                    raise PermissionError("Write access denied")
                src = (root / ".arsin_trash" / trash_name).resolve()
                if not src.exists() or not src.is_relative_to(root / ".arsin_trash"):
                    raise FileNotFoundError("Trashed item not found")
                parts = trash_name.split("_", 2)
                orig_name = parts[2] if len(parts) == 3 else trash_name
                dest = (root / orig_name).resolve()
                if dest.exists():
                    dest = root / f"restored_{int(time.time())}_{orig_name}"
                shutil.move(str(src), str(dest))
                self.state.log("RESTORE", user["username"], self._client_ip(), f"{share['name']}/{dest.name}")
                self._send_json({"ok": True, "restored_as": dest.name})
                return

            if path == "/api/trash/empty":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                shares_to_clean = [self.state.config.get_share(share_id)] if share_id else self.state.config.list_shares()
                removed = 0
                for s in shares_to_clean:
                    if not s or not self.state.can_write(user, s):
                        continue
                    tdir = Path(s["path"]).resolve() / ".arsin_trash"
                    if tdir.exists() and tdir.is_dir():
                        for child in list(tdir.iterdir()):
                            if child.is_dir():
                                shutil.rmtree(child)
                            else:
                                child.unlink()
                            removed += 1
                self.state.log("EMPTY_TRASH", user["username"], self._client_ip(), f"{removed} items")
                self._send_json({"ok": True, "removed": removed})
                return

            if path == "/api/move":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                src_share_id = str(body.get("src_share", ""))
                src_paths = body.get("src_paths", [])
                dst_share_id = str(body.get("dst_share", src_share_id))
                dst_path = str(body.get("dst_path", ""))
                mode = str(body.get("mode", "move"))  # "move" or "copy"

                dst_share, dst_root, dst_dir = self.state.resolve_path(dst_share_id, dst_path)
                if not self.state.can_write(user, dst_share):
                    raise PermissionError("Destination folder is read-only")
                if not dst_dir.is_dir():
                    raise ValueError("Destination must be a folder")

                for rel in src_paths:
                    src_share, src_root, src_target = self.state.resolve_path(src_share_id, str(rel))
                    if mode == "move" and not self.state.can_write(user, src_share):
                        raise PermissionError("Source folder is read-only")
                    if src_target == src_root:
                        raise PermissionError("Cannot move/copy root share")
                    final_dest = (dst_dir / src_target.name).resolve()
                    if not final_dest.is_relative_to(dst_root):
                        raise PermissionError("Invalid destination")
                    if src_target.is_dir() and final_dest.is_relative_to(src_target):
                        raise ValueError("Cannot move/copy a folder into itself")
                    if final_dest.exists():
                        raise ValueError(f"Already exists: {src_target.name}")
                    if mode == "copy":
                        if src_target.is_dir():
                            shutil.copytree(src_target, final_dest)
                        else:
                            shutil.copy2(src_target, final_dest)
                    else:
                        shutil.move(str(src_target), str(final_dest))
                self.state.log(mode.upper(), user["username"], self._client_ip(), f"{len(src_paths)} item(s) -> {dst_share['name']}/{dst_path}")
                self._send_json({"ok": True})
                return

            if path == "/api/text":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body(max_bytes=20 * 1024 * 1024)
                share_id = str(body.get("share", ""))
                rel_path = str(body.get("path", ""))
                content = str(body.get("content", ""))
                share, root, target = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share):
                    raise PermissionError("Write access denied")
                if target == root or target.is_dir():
                    raise ValueError("Target must be a file")
                target.write_text(content, encoding="utf-8")
                self.state.log("EDIT", user["username"], self._client_ip(), f"{share['name']}/{rel_path}")
                self._send_json({"ok": True})
                return

            if path == "/api/zip":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                share_id = str(body.get("share", ""))
                paths = body.get("paths", [])
                if not isinstance(paths, list) or not paths:
                    raise ValueError("No paths specified")
                self._handle_zip_download(user, share_id, [str(p) for p in paths])
                return

            if path == "/api/clipboard":
                user = self._require_auth()
                if not user:
                    return
                body = self._read_json_body()
                text = str(body.get("text", "")).strip()
                if not text:
                    raise ValueError("Clipboard text cannot be empty")
                item = {
                    "id": secrets.token_hex(6),
                    "text": text[:20000],
                    "user": user["username"],
                    "time": datetime.now().strftime("%H:%M:%S"),
                }
                with self.state._lock:
                    self.state.clipboard.appendleft(item)
                self.state.log("CLIPBOARD", user["username"], self._client_ip(), f"{len(text)} chars")
                self._send_json({"ok": True, "item": item})
                return

            # --- Admin write endpoints ---
            if path == "/api/admin/shares":
                user = self._require_admin()
                if not user:
                    return
                body = self._read_json_body()
                action = body.get("action", "add")
                if action == "add":
                    entry = self.state.config.add_share(
                        str(body.get("path", "")),
                        body.get("name"),
                        bool(body.get("writable", True)),
                    )
                    self.state.log("ADMIN_SHARE_ADD", user["username"], self._client_ip(), entry["path"])
                    self._send_json({"ok": True, "share": entry})
                elif action == "toggle":
                    entry = self.state.config.toggle_share_writable(str(body.get("id", "")))
                    self._send_json({"ok": True, "share": entry})
                elif action == "remove":
                    ok = self.state.config.remove_share(str(body.get("id", "")))
                    self._send_json({"ok": ok})
                else:
                    raise ValueError("Unknown action")
                return

            if path == "/api/admin/users":
                user = self._require_admin()
                if not user:
                    return
                body = self._read_json_body()
                action = body.get("action", "upsert")
                if action == "upsert":
                    u = self.state.config.upsert_user(
                        str(body.get("username", "")),
                        body.get("password") or None,
                        str(body.get("role", "user")),
                        bool(body.get("can_write", True)),
                    )
                    self.state.log("ADMIN_USER", user["username"], self._client_ip(), u["username"])
                    self._send_json({"ok": True, "user": u})
                elif action == "delete":
                    ok = self.state.config.delete_user(str(body.get("username", "")))
                    self._send_json({"ok": ok})
                else:
                    raise ValueError("Unknown action")
                return

            if path == "/api/admin/options":
                user = self._require_admin()
                if not user:
                    return
                body = self._read_json_body()
                opts = self.state.config.update_options(**body)
                self.state.log("ADMIN_OPTS", user["username"], self._client_ip(), json.dumps(opts, ensure_ascii=False))
                self._send_json({"ok": True, "options": opts})
                return

            if path == "/api/admin/kick":
                user = self._require_admin()
                if not user:
                    return
                body = self._read_json_body()
                sid = str(body.get("session_id", ""))
                ok = self.state.kick_session(sid)
                self.state.log("ADMIN_KICK", user["username"], self._client_ip(), sid)
                self._send_json({"ok": ok})
                return

            self._send_json({"error": "Not found"}, status=404)
        except FileExistsError:
            self._send_json({"error": "فایل یا پوشه‌ای با این نام از قبل وجود دارد"}, status=409)
        except PermissionError as e:
            self._send_json({"error": str(e)}, status=403)
        except FileNotFoundError as e:
            self._send_json({"error": str(e)}, status=404)
        except ValueError as e:
            self._send_json({"error": str(e)}, status=400)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass
        except Exception as e:
            self._send_json({"error": f"Server error: {e}"}, status=500)

    def do_DELETE(self) -> None:
        parsed = urllib.parse.urlsplit(self.path)
        qs = urllib.parse.parse_qs(parsed.query)
        if parsed.path == "/api/clipboard":
            user = self._require_auth()
            if not user:
                return
            cid = qs.get("id", [""])[0]
            with self.state._lock:
                self.state.clipboard = collections.deque(
                    [x for x in self.state.clipboard if x["id"] != cid], maxlen=50
                )
            self._send_json({"ok": True})
            return
        if parsed.path == "/api/share_links":
            user = self._require_auth()
            if not user:
                return
            code = qs.get("code", [""])[0]
            ok = self.state.config.delete_share_link(code)
            self._send_json({"ok": ok})
            return
        self._send_json({"error": "Not found"}, status=404)

    # --- Specific Handlers ---
    def _handle_list(
        self,
        user: Dict[str, Any],
        share_id: str,
        rel_path: str,
        sort_by: str,
        order: str,
    ) -> None:
        share, root, target = self.state.resolve_path(share_id, rel_path, user=user)
        if not target.is_dir():
            raise ValueError("Not a directory")

        items: List[Dict[str, Any]] = []
        subtitles_in_dir = set()
        try:
            entries = list(os.scandir(target))
        except PermissionError:
            raise PermissionError("OS denied access to this directory")

        for entry in entries:
            if entry.is_file() and Path(entry.name).suffix.lower() in (".srt", ".vtt"):
                subtitles_in_dir.add(Path(entry.name).stem.lower())

        hidden_set = {
            h.lower() for h in self.state.config.get_options().get("hidden_folders", [])
        }
        hidden_set.add(".arsin_trash")

        for entry in entries:
            if entry.name.lower() in hidden_set:
                continue
            try:
                is_dir = entry.is_dir(follow_symlinks=False)
                st = entry.stat(follow_symlinks=False)
                rel_child = (
                    Path(entry.path).resolve().relative_to(root).as_posix()
                    if not entry.is_symlink()
                    else (f"{rel_path.strip('/')}/{entry.name}").lstrip("/")
                )
                kind = classify_file(entry.name, is_dir)
                has_sub = (
                    kind == "video" and Path(entry.name).stem.lower() in subtitles_in_dir
                )
                items.append(
                    {
                        "name": entry.name,
                        "path": rel_child,
                        "is_dir": is_dir,
                        "kind": kind,
                        "size": 0 if is_dir else st.st_size,
                        "mtime": int(st.st_mtime),
                        "ext": "" if is_dir else Path(entry.name).suffix.lower(),
                        "has_subtitle": has_sub,
                    }
                )
            except Exception:
                continue

        reverse = order == "desc"
        if sort_by == "size":
            items.sort(key=lambda x: (not x["is_dir"], x["size"]), reverse=reverse)
        elif sort_by == "date":
            items.sort(key=lambda x: (not x["is_dir"], x["mtime"]), reverse=reverse)
        elif sort_by == "type":
            items.sort(key=lambda x: (not x["is_dir"], x["kind"], x["name"].lower()), reverse=reverse)
        else:
            items.sort(key=lambda x: (not x["is_dir"], x["name"].lower()), reverse=reverse)
        # Always keep folders on top when ascending
        if not reverse:
            items.sort(key=lambda x: not x["is_dir"])

        norm_rel = target.relative_to(root).as_posix()
        if norm_rel == ".":
            norm_rel = ""

        self._send_json(
            {
                "share": {
                    "id": share["id"],
                    "name": share["name"],
                    "writable": self.state.can_write(user, share),
                },
                "path": norm_rel,
                "items": items,
            }
        )

    def _handle_search(
        self, user: Dict[str, Any], query: str, share_id: str, ftype: str
    ) -> None:
        if not query and ftype == "all":
            self._send_json({"results": []})
            return

        shares_to_scan = (
            [self.state.config.get_share(share_id)]
            if share_id
            else (
                self.state.config.list_guest_shares()
                if user.get("role") == "guest"
                else self.state.config.list_shares()
            )
        )
        if user.get("role") == "guest":
            shares_to_scan = [s for s in shares_to_scan if s and s["id"] in ("guest_main", "guest_temp")]
        results: List[Dict[str, Any]] = []
        max_results = 250

        hidden_set = {
            h.lower() for h in self.state.config.get_options().get("hidden_folders", [])
        }
        for s in shares_to_scan:
            if not s:
                continue
            root = Path(s["path"]).resolve()
            if not root.exists():
                continue
            for dirpath, dirnames, filenames in os.walk(root):
                # Skip hidden / system heavy dirs
                dirnames[:] = [
                    d for d in dirnames if not d.startswith(".") and d.lower() not in hidden_set and d not in (".arsin_trash", "$RECYCLE.BIN", "System Volume Information", "node_modules")
                ]
                cur = Path(dirpath)
                for name in filenames + dirnames:
                    is_dir = name in dirnames
                    if query and query not in name.lower():
                        continue
                    kind = classify_file(name, is_dir)
                    if ftype != "all" and kind != ftype:
                        continue
                    full = cur / name
                    try:
                        st = full.stat()
                        rel = full.relative_to(root).as_posix()
                        results.append(
                            {
                                "share_id": s["id"],
                                "share_name": s["name"],
                                "name": name,
                                "path": rel,
                                "is_dir": is_dir,
                                "kind": kind,
                                "size": 0 if is_dir else st.st_size,
                                "mtime": int(st.st_mtime),
                            }
                        )
                    except Exception:
                        continue
                    if len(results) >= max_results:
                        break
                if len(results) >= max_results:
                    break
            if len(results) >= max_results:
                break

        self._send_json({"results": results, "truncated": len(results) >= max_results})

    def _handle_file_transfer(
        self,
        parsed: urllib.parse.SplitResult,
        force_download: bool = False,
        head_only: bool = False,
    ) -> None:
        qs = urllib.parse.parse_qs(parsed.query)
        share_id = qs.get("share", [""])[0]
        rel_path = qs.get("path", [""])[0]
        mt = qs.get("mt", [""])[0]

        user = self._current_user()
        if not user:
            if not (mt and self.state.verify_media_token(mt, share_id, rel_path)):
                self._send_json({"error": "Authentication required"}, status=401)
                return
            username = "media-player"
        else:
            username = user["username"]

        share, _root, target = self.state.resolve_path(share_id, rel_path, user=user)
        if not target.exists() or not target.is_file():
            raise FileNotFoundError("File not found")

        file_size = target.stat().st_size
        mime_type, _ = mimetypes.guess_type(target.name)
        if not mime_type:
            mime_type = "application/octet-stream"

        range_header = self.headers.get("Range")
        start = 0
        end = file_size - 1
        status_code = HTTPStatus.OK

        if range_header and range_header.startswith("bytes="):
            spec = range_header[6:].split(",")[0].strip()
            try:
                if spec.startswith("-"):
                    suffix = int(spec[1:])
                    start = max(0, file_size - suffix)
                else:
                    parts = spec.split("-", 1)
                    start = int(parts[0])
                    if parts[1]:
                        end = min(file_size - 1, int(parts[1]))
                if start > end or start >= file_size:
                    self.send_response(HTTPStatus.REQUESTED_RANGE_NOT_SATISFIABLE)
                    self.send_header("Content-Range", f"bytes */{file_size}")
                    self.end_headers()
                    return
                status_code = HTTPStatus.PARTIAL_CONTENT
            except ValueError:
                start, end = 0, file_size - 1

        length = max(0, end - start + 1) if file_size > 0 else 0

        self.send_response(status_code)
        self.send_header("Content-Type", mime_type)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(length))
        if status_code == HTTPStatus.PARTIAL_CONTENT:
            self.send_header("Content-Range", f"bytes {start}-{end}/{file_size}")
        if force_download:
            quoted = urllib.parse.quote(target.name)
            self.send_header(
                "Content-Disposition",
                f"attachment; filename=\"download\"; filename*=UTF-8''{quoted}",
            )
        else:
            self.send_header("Cache-Control", "private, max-age=3600")
        self.end_headers()

        if head_only or length == 0:
            return

        if start == 0:
            action = "DOWNLOAD" if force_download else "STREAM"
            self.state.log(action, username, self._client_ip(), f"{share['name']}/{rel_path}")

        remaining = length
        sent_total = 0
        with open(target, "rb") as f:
            f.seek(start)
            while remaining > 0:
                chunk = f.read(min(CHUNK_SIZE, remaining))
                if not chunk:
                    break
                self.wfile.write(chunk)
                remaining -= len(chunk)
                sent_total += len(chunk)
        self.state.add_bytes(sent=sent_total)

    def _handle_subtitle(self, parsed: urllib.parse.SplitResult) -> None:
        qs = urllib.parse.parse_qs(parsed.query)
        share_id = qs.get("share", [""])[0]
        rel_path = qs.get("path", [""])[0]
        mt = qs.get("mt", [""])[0]

        if not self._current_user():
            if not (mt and self.state.verify_media_token(mt, share_id, rel_path)):
                self._send_json({"error": "Authentication required"}, status=401)
                return

        _share, _root, video_path = self.state.resolve_path(share_id, rel_path)
        stem = video_path.stem
        vtt_candidate = video_path.with_name(stem + ".vtt")
        srt_candidate = video_path.with_name(stem + ".srt")

        if vtt_candidate.exists() and vtt_candidate.is_file():
            data = vtt_candidate.read_bytes()
            self._send_bytes(data, "text/vtt; charset=utf-8")
            return
        if srt_candidate.exists() and srt_candidate.is_file():
            vtt = srt_to_vtt(srt_candidate.read_bytes()).encode("utf-8")
            self._send_bytes(vtt, "text/vtt; charset=utf-8")
            return
        self._send_json({"error": "No subtitle found"}, status=404)

    def _handle_thumb(self, share_id: str, rel_path: str) -> None:
        _share, _root, target = self.state.resolve_path(share_id, rel_path)
        if not target.exists() or not target.is_file():
            raise FileNotFoundError("Image not found")
        thumb = self.state.get_thumbnail(target)
        if thumb:
            self._send_bytes(
                thumb,
                "image/jpeg",
                extra_headers={"Cache-Control": "private, max-age=86400"},
            )
            return
        # Fallback to original if small (< 4 MB)
        if target.stat().st_size < 4 * 1024 * 1024:
            mime, _ = mimetypes.guess_type(target.name)
            self._send_bytes(target.read_bytes(), mime or "image/jpeg")
        else:
            self._send_json({"error": "Thumbnail unavailable"}, status=404)

    def _handle_read_text(self, share_id: str, rel_path: str) -> None:
        _share, _root, target = self.state.resolve_path(share_id, rel_path)
        if not target.exists() or not target.is_file():
            raise FileNotFoundError("File not found")
        size = target.stat().st_size
        if size > 5 * 1024 * 1024:
            raise ValueError("فایل متنی بزرگ‌تر از ۵ مگابایت است")
        raw = target.read_bytes()
        text = None
        for enc in ("utf-8-sig", "utf-8", "cp1256", "latin-1"):
            try:
                text = raw.decode(enc)
                break
            except Exception:
                continue
        if text is None:
            text = raw.decode("utf-8", errors="replace")
        self._send_json({"content": text, "size": size, "name": target.name})

    def _handle_upload(self, user: Dict[str, Any]) -> None:
        share_id = self.headers.get("X-Share-Id", "").strip()
        rel_dir = urllib.parse.unquote(self.headers.get("X-Dir-Path", "")).strip()
        rel_file = urllib.parse.unquote(self.headers.get("X-File-Path", "")).strip()
        content_len = int(self.headers.get("Content-Length", "0") or "0")

        if not share_id or not rel_file:
            raise ValueError("Missing upload headers")

        max_mb = self.state.config.get_options().get("max_upload_mb", 0)
        if max_mb > 0 and content_len > max_mb * 1024 * 1024:
            raise ValueError(f"حجم فایل بیشتر از سقف مجاز ({max_mb} MB) است")

        # Validate relative path components
        parts = [sanitize_filename(p) for p in rel_file.replace("\\", "/").split("/") if p]
        if not parts:
            raise ValueError("Invalid filename")

        share, root, parent_dir = self.state.resolve_path(share_id, rel_dir, user=user)
        if not self.state.can_write(user, share):
            raise PermissionError("Write access denied for this folder")

        dest_path = (parent_dir / Path(*parts)).resolve()
        if not dest_path.is_relative_to(root):
            raise PermissionError("Upload path outside shared folder")

        dest_path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = dest_path.with_name(f".lanshare_upload_{secrets.token_hex(4)}.part")

        received = 0
        try:
            with open(tmp_path, "wb") as out:
                remaining = content_len
                while remaining > 0:
                    chunk = self.rfile.read(min(CHUNK_SIZE, remaining))
                    if not chunk:
                        break
                    out.write(chunk)
                    remaining -= len(chunk)
                    received += len(chunk)
            os.replace(tmp_path, dest_path)
        except Exception:
            if tmp_path.exists():
                try:
                    tmp_path.unlink()
                except Exception:
                    pass
            raise

        self.state.add_bytes(received=received)
        self.state.log(
            "UPLOAD",
            user["username"],
            self._client_ip(),
            f"{share['name']}/{dest_path.relative_to(root).as_posix()} ({received // 1024} KB)",
        )
        self._send_json({"ok": True, "size": received})

    def _handle_zip_download(
        self, user: Dict[str, Any], share_id: str, rel_paths: List[str]
    ) -> None:
        share, _root, _ = self.state.resolve_path(share_id, "")
        targets: List[Path] = []
        for rp in rel_paths:
            _, _, t = self.state.resolve_path(share_id, rp)
            if t.exists():
                targets.append(t)
        if not targets:
            raise FileNotFoundError("Nothing to archive")

        zip_name = (
            f"{targets[0].name}.zip"
            if len(targets) == 1
            else f"{share['name']}_selected.zip"
        )

        # Build ZIP in a spooled temp file (keeps small zips in RAM, large ones on disk)
        with tempfile.SpooledTemporaryFile(max_size=16 * 1024 * 1024) as spooled:
            with zipfile.ZipFile(spooled, "w", compression=zipfile.ZIP_STORED) as zf:
                for t in targets:
                    if t.is_file():
                        zf.write(t, arcname=t.name)
                    elif t.is_dir():
                        base_parent = t.parent
                        for dirpath, _dirnames, filenames in os.walk(t):
                            for fn in filenames:
                                full = Path(dirpath) / fn
                                try:
                                    zf.write(full, arcname=full.relative_to(base_parent).as_posix())
                                except Exception:
                                    continue
            spooled.seek(0, os.SEEK_END)
            total_size = spooled.tell()
            spooled.seek(0)

            self.send_response(200)
            self.send_header("Content-Type", "application/zip")
            self.send_header("Content-Length", str(total_size))
            quoted = urllib.parse.quote(zip_name)
            self.send_header(
                "Content-Disposition",
                f"attachment; filename=\"archive.zip\"; filename*=UTF-8''{quoted}",
            )
            self.end_headers()

            sent = 0
            while True:
                chunk = spooled.read(CHUNK_SIZE)
                if not chunk:
                    break
                self.wfile.write(chunk)
                sent += len(chunk)
            self.state.add_bytes(sent=sent)
            self.state.log("ZIP", user["username"], self._client_ip(), f"{zip_name} ({len(targets)} items)")

    def _handle_file_info(self, share_id: str, rel_path: str) -> None:
        _share, _root, target = self.state.resolve_path(share_id, rel_path)
        if not target.exists():
            raise FileNotFoundError("File not found")
        st = target.stat()
        mime, _ = mimetypes.guess_type(target.name)
        info: Dict[str, Any] = {
            "name": target.name,
            "is_dir": target.is_dir(),
            "size": 0 if target.is_dir() else st.st_size,
            "mtime": int(st.st_mtime),
            "ctime": int(st.st_ctime),
            "mime": mime or ("inode/directory" if target.is_dir() else "application/octet-stream"),
            "md5": None,
            "sha256": None,
        }
        if target.is_file() and st.st_size <= 512 * 1024 * 1024:
            h_md5 = hashlib.md5()
            h_sha = hashlib.sha256()
            with open(target, "rb") as f:
                while True:
                    chunk = f.read(CHUNK_SIZE)
                    if not chunk:
                        break
                    h_md5.update(chunk)
                    h_sha.update(chunk)
            info["md5"] = h_md5.hexdigest()
            info["sha256"] = h_sha.hexdigest()
        self._send_json(info)

    def _handle_list_trash(self, user: Dict[str, Any]) -> None:
        items: List[Dict[str, Any]] = []
        for s in self.state.config.list_shares():
            if not self.state.can_write(user, s):
                continue
            tdir = Path(s["path"]).resolve() / ".arsin_trash"
            if not tdir.exists() or not tdir.is_dir():
                continue
            for entry in os.scandir(tdir):
                try:
                    st = entry.stat(follow_symlinks=False)
                    parts = entry.name.split("_", 2)
                    orig_name = parts[2] if len(parts) == 3 else entry.name
                    ts = int(parts[0]) if len(parts) == 3 and parts[0].isdigit() else int(st.st_mtime)
                    items.append(
                        {
                            "share_id": s["id"],
                            "share_name": s["name"],
                            "trash_name": entry.name,
                            "orig_name": orig_name,
                            "is_dir": entry.is_dir(follow_symlinks=False),
                            "size": 0 if entry.is_dir(follow_symlinks=False) else st.st_size,
                            "deleted_at": ts,
                        }
                    )
                except Exception:
                    continue
        items.sort(key=lambda x: x["deleted_at"], reverse=True)
        self._send_json({"items": items})

    def _handle_public_share_link(self, code: str, qs: Dict[str, List[str]], is_post: bool = False) -> None:
        lk = self.state.config.get_share_link(code)
        if not lk:
            self._send_bytes(
                "<!doctype html><html dir='rtl'><meta charset='utf-8'><body style='font-family:Tahoma;text-align:center;padding:60px;background:#0f172a;color:#f8fafc;'><h2>لینک اشتراک منقضی شده یا وجود ندارد.</h2></body></html>".encode("utf-8"),
                "text/html; charset=utf-8",
                status=404,
            )
            return

        pin_ok = not lk.get("pin_hash")
        pin_err = ""
        if not pin_ok:
            supplied_pin = qs.get("pin", [""])[0]
            if is_post:
                form = self._read_form_body()
                supplied_pin = form.get("pin", "")
            if supplied_pin and verify_password(supplied_pin, lk["pin_hash"]):
                pin_ok = True
            elif supplied_pin or is_post:
                pin_err = "رمز (PIN) اشتباه است."

        if not pin_ok:
            err_div = f"<div style='color:#f87171;margin-bottom:10px;'>{pin_err}</div>" if pin_err else ""
            page = (
                f"<!doctype html><html dir='rtl'><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
                f"<title>{APP_NAME} — لینک اشتراک</title>"
                f"<body style='font-family:Tahoma,sans-serif;background:#0f172a;color:#f8fafc;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;'>"
                f"<form method='POST' action='/s/{code}' style='background:#1e293b;padding:26px;border-radius:14px;border:1px solid #334155;width:320px;text-align:center;'>"
                f"<h3 style='margin-top:0;color:#38bdf8;'>🔒 فایل محافظت‌شده با رمز</h3>"
                f"<p style='font-size:13px;color:#94a3b8;'>{lk['name']}</p>{err_div}"
                f"<input name='pin' type='password' placeholder='رمز عبور لینک' style='width:90%;padding:9px;border-radius:8px;border:1px solid #475569;background:#0f172a;color:#fff;margin-bottom:12px;'>"
                f"<button type='submit' style='width:96%;padding:10px;border:none;border-radius:8px;background:#38bdf8;color:#0f172a;font-weight:bold;cursor:pointer;'>باز کردن</button>"
                f"</form></body></html>"
            ).encode("utf-8")
            self._send_bytes(page, "text/html; charset=utf-8")
            return

        # Authorized via link (+ optional PIN)
        share_id, rel_path = lk["share_id"], lk["path"]
        _share, _root, target = self.state.resolve_path(share_id, rel_path)
        if not target.exists():
            raise FileNotFoundError("Shared file no longer exists")

        action = qs.get("action", [""])[0]
        if action == "download":
            self.state.config.increment_share_link_download(code)
            if target.is_dir():
                self._handle_zip_download({"username": f"guest:{code}", "role": "user", "can_write": False}, share_id, [rel_path])
            else:
                mt = self.state.make_media_token(share_id, rel_path, lk.get("created_by") or "admin")
                q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "mt": mt})
                self._redirect(f"/api/download?{q}")
            return

        # Render clean public download/stream card
        pin_qs = f"&pin={urllib.parse.quote(qs.get('pin', [''])[0] or (self._read_form_body().get('pin', '') if False else ''))}" if lk.get("pin_hash") else ""
        # Use signed media token for direct streaming/download
        mt = self.state.make_media_token(share_id, rel_path, lk.get("created_by") or "admin")
        q_mt = urllib.parse.urlencode({"share": share_id, "path": rel_path, "mt": mt})
        kind = classify_file(target.name, target.is_dir())
        media_html = ""
        if kind == "video":
            media_html = f"<video controls style='width:100%;max-height:460px;background:#000;border-radius:10px;margin:12px 0;'><source src='/api/stream?{q_mt}'></video>"
        elif kind == "audio":
            media_html = f"<audio controls style='width:100%;margin:12px 0;'><source src='/api/stream?{q_mt}'></audio>"
        elif kind == "image":
            media_html = f"<img src='/api/stream?{q_mt}' style='max-width:100%;max-height:460px;border-radius:10px;margin:12px 0;'>"

        dl_href = f"/s/{code}?action=download" + (f"&pin={urllib.parse.quote(qs.get('pin', [''])[0])}" if qs.get("pin") else "")
        if not target.is_dir():
            dl_href = f"/api/download?{q_mt}"

        size_txt = "پوشه (دانلود ZIP)" if target.is_dir() else f"{round(target.stat().st_size / (1024*1024), 2)} MB"
        page = (
            f"<!doctype html><html dir='rtl'><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
            f"<title>{lk['name']} — {APP_NAME}</title>"
            f"<body style='font-family:Tahoma,sans-serif;background:#0f172a;color:#f8fafc;padding:24px;margin:0;'>"
            f"<div style='max-width:680px;margin:30px auto;background:#1e293b;border:1px solid #334155;border-radius:16px;padding:24px;text-align:center;'>"
            f"<div style='color:#38bdf8;font-weight:bold;font-size:14px;margin-bottom:6px;'>{APP_NAME} — اشتراک موقت</div>"
            f"<h2 style='margin:6px 0;word-break:break-word;'>{lk['name']}</h2>"
            f"<div style='color:#94a3b8;font-size:13px;margin-bottom:14px;'>حجم: {size_txt}</div>"
            f"{media_html}"
            f"<div style='margin-top:14px;'><a href='{dl_href}' style='display:inline-block;padding:11px 24px;background:#38bdf8;color:#0f172a;font-weight:bold;border-radius:10px;text-decoration:none;'>⬇️ دانلود فایل</a></div>"
            f"</div></body></html>"
        ).encode("utf-8")
        self._send_bytes(page, "text/html; charset=utf-8")

    # --- Retro (Windows 7 / Legacy Browser) Handlers ---
    def _handle_retro_get(self, path: str, qs: Dict[str, List[str]]) -> None:
        from core import retro

        if path == "/retro/login":
            self._send_bytes(
                retro.render_login(
                    self.state.config.server_name,
                    guest_enabled=self.state.config.get_options().get("guest_enabled", True),
                ),
                "text/html; charset=utf-8",
                extra_headers={"Cache-Control": "no-store"},
            )
            return

        if path == "/retro/logout":
            user = self._current_user()
            self.state.delete_session(self._get_session_token())
            if user:
                self.state.log("LOGOUT", user["username"], self._client_ip(), "retro")
            cookie = "lanshare_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0"
            self._redirect("/retro/login", extra_headers={"Set-Cookie": cookie})
            return

        user = self._current_user()
        if not user:
            self._redirect("/retro/login")
            return

        share_id = qs.get("share", [""])[0]
        rel_path = qs.get("path", [""])[0]
        msg = qs.get("msg", [""])[0]
        err = qs.get("err", [""])[0]

        if path in ("/retro", "/retro/"):
            html_bytes = retro.render_browse(self.state, user, share_id, rel_path, msg=msg, err=err)
        elif path == "/retro/search":
            q = qs.get("q", [""])[0]
            html_bytes = retro.render_search(self.state, user, q, share_id)
        elif path == "/retro/play":
            host_hdr = self.headers.get("Host") or f"{self.state.config.get_active_ips()[0]}:{self.state.config.port}"
            html_bytes = retro.render_media_player(self.state, user, share_id, rel_path, host_hdr)
        elif path == "/retro/view":
            html_bytes = retro.render_image_view(self.state, user, share_id, rel_path)
        elif path == "/retro/edit":
            html_bytes = retro.render_text_edit(self.state, user, share_id, rel_path, saved=(qs.get("saved", [""])[0] == "1"))
        elif path == "/retro/rename":
            html_bytes = retro.render_rename(self.state, user, share_id, rel_path)
        elif path == "/retro/clipboard":
            html_bytes = retro.render_clipboard(self.state, user)
        else:
            self._redirect("/retro")
            return

        self._send_bytes(
            html_bytes,
            "text/html; charset=utf-8",
            extra_headers={"Cache-Control": "no-store"},
        )

    def _handle_retro_post(self, path: str, qs: Dict[str, List[str]]) -> None:
        from core import retro

        if path == "/retro/guest":
            if not self.state.config.get_options().get("guest_enabled", True):
                self._send_bytes(
                    retro.render_login(self.state.config.server_name, "ورود مهمان غیرفعال است.", guest_enabled=False),
                    "text/html; charset=utf-8",
                    status=403,
                )
                return
            ip = self._client_ip()
            guest_user = {"username": "مهمان (Guest)", "role": "guest", "can_write": True}
            token = self.state.create_session(guest_user, ip)
            self.state.log("GUEST_LOGIN", "guest", ip, "retro")
            cookie = f"lanshare_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age={SESSION_TTL}"
            self._redirect("/retro", extra_headers={"Set-Cookie": cookie})
            return

        if path == "/retro/login":
            ip = self._client_ip()
            if not self.state.check_rate_limit(ip):
                self._send_bytes(
                    retro.render_login(self.state.config.server_name, "تعداد تلاش‌های ناموفق زیاد است. چند دقیقه صبر کنید."),
                    "text/html; charset=utf-8",
                    status=429,
                )
                return
            form = self._read_form_body()
            username = form.get("username", "").strip()
            password = form.get("password", "")
            user = self.state.config.authenticate(username, password)
            if not user:
                self.state.record_login_failure(ip)
                self.state.log("LOGIN_FAIL", username or "?", ip, "retro")
                self._send_bytes(
                    retro.render_login(self.state.config.server_name, "نام کاربری یا کلمه عبور اشتباه است."),
                    "text/html; charset=utf-8",
                    status=401,
                )
                return
            token = self.state.create_session(user, ip)
            self.state.log("LOGIN", user["username"], ip, "retro")
            cookie = f"lanshare_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age={SESSION_TTL}"
            self._redirect("/retro", extra_headers={"Set-Cookie": cookie})
            return

        user = self._current_user()
        if not user:
            self._redirect("/retro/login")
            return

        if path == "/retro/upload":
            share_id = qs.get("share", [""])[0]
            rel_path = qs.get("path", [""])[0]
            try:
                share, root, target_dir = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share):
                    raise PermissionError("اجازه نوشتن در این پوشه وجود ندارد")
                ctype = self.headers.get("Content-Type", "")
                clen = int(self.headers.get("Content-Length", "0") or "0")
                saved, total_b = retro.save_multipart_uploads(self.rfile, ctype, clen, target_dir, root)
                self.state.add_bytes(received=total_b)
                self.state.log("UPLOAD", user["username"], self._client_ip(), f"retro {saved} file(s) -> {share['name']}/{rel_path}")
                q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "msg": f"{saved} فایل با موفقیت آپلود شد."})
            except Exception as e:
                q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "err": str(e)})
            self._redirect(f"/retro?{q}")
            return

        form = self._read_form_body(max_bytes=20 * 1024 * 1024)

        if path == "/retro/mkdir":
            share_id = form.get("share", "")
            rel_path = form.get("path", "")
            try:
                name = sanitize_filename(form.get("name", ""))
                share, _root, parent = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share):
                    raise PermissionError("اجازه نوشتن ندارید")
                (parent / name).mkdir(parents=False, exist_ok=False)
                self.state.log("MKDIR", user["username"], self._client_ip(), f"retro {share['name']}/{rel_path}/{name}")
                q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "msg": f"پوشه «{name}» ساخته شد."})
            except Exception as e:
                q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "err": str(e)})
            self._redirect(f"/retro?{q}")
            return

        if path == "/retro/rename":
            share_id = form.get("share", "")
            rel_path = form.get("path", "")
            back = form.get("back", "")
            try:
                new_name = sanitize_filename(form.get("new_name", ""))
                share, root, target = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share) or target == root:
                    raise PermissionError("اجازه تغییر نام ندارید")
                dest = (target.parent / new_name).resolve()
                if not dest.is_relative_to(root):
                    raise PermissionError("مسیر نامعتبر")
                target.rename(dest)
                self.state.log("RENAME", user["username"], self._client_ip(), f"retro {target.name} -> {new_name}")
                q = urllib.parse.urlencode({"share": share_id, "path": back, "msg": "تغییر نام انجام شد."})
            except Exception as e:
                q = urllib.parse.urlencode({"share": share_id, "path": back, "err": str(e)})
            self._redirect(f"/retro?{q}")
            return

        if path == "/retro/delete":
            share_id = form.get("share", "")
            rel_path = form.get("path", "")
            back = form.get("back", "")
            try:
                share, root, target = self.state.resolve_path(share_id, rel_path)
                if not self.state.can_write(user, share) or target == root:
                    raise PermissionError("اجازه حذف ندارید")
                if target.is_dir():
                    shutil.rmtree(target)
                elif target.exists():
                    target.unlink()
                self.state.log("DELETE", user["username"], self._client_ip(), f"retro {share['name']}/{rel_path}")
                q = urllib.parse.urlencode({"share": share_id, "path": back, "msg": "حذف شد."})
            except Exception as e:
                q = urllib.parse.urlencode({"share": share_id, "path": back, "err": str(e)})
            self._redirect(f"/retro?{q}")
            return

        if path == "/retro/edit":
            share_id = form.get("share", "")
            rel_path = form.get("path", "")
            content = form.get("content", "")
            share, root, target = self.state.resolve_path(share_id, rel_path)
            if not self.state.can_write(user, share) or target == root or target.is_dir():
                raise PermissionError("اجازه ذخیره ندارید")
            target.write_text(content, encoding="utf-8")
            self.state.log("EDIT", user["username"], self._client_ip(), f"retro {share['name']}/{rel_path}")
            q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "saved": "1"})
            self._redirect(f"/retro/edit?{q}")
            return

        if path == "/retro/clipboard":
            text = form.get("text", "").strip()
            if text:
                item = {
                    "id": secrets.token_hex(6),
                    "text": text[:20000],
                    "user": user["username"],
                    "time": datetime.now().strftime("%H:%M:%S"),
                }
                with self.state._lock:
                    self.state.clipboard.appendleft(item)
                self.state.log("CLIPBOARD", user["username"], self._client_ip(), f"retro {len(text)} chars")
            self._redirect("/retro/clipboard")
            return

        self._redirect("/retro")


class LanShareServer:
    """Lifecycle controller for the multi-threaded HTTP server."""

    def __init__(
        self,
        config: ConfigManager,
        on_log: Optional[Callable[[Dict[str, Any]], None]] = None,
    ) -> None:
        self.config = config
        self.state = ServerState(config, on_log=on_log)
        self._httpd: Optional[ThreadingHTTPServer] = None
        self._thread: Optional[threading.Thread] = None
        self._running = False

    @property
    def is_running(self) -> bool:
        return self._running

    def start(self) -> Tuple[str, int]:
        if self._running:
            return self.config.host, self.config.port
        host = self.config.host
        port = self.config.port

        class _Server(ThreadingHTTPServer):
            allow_reuse_address = True
            daemon_threads = True

        httpd = _Server((host, port), LanShareHandler)
        httpd.state = self.state  # type: ignore[attr-defined]
        self._httpd = httpd
        self._running = True
        self._thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        self._thread.start()
        self._cleanup_thread = threading.Thread(target=self._guest_temp_cleanup_loop, daemon=True)
        self._cleanup_thread.start()
        self.state.log("SERVER", "system", "local", f"Started on {self.config.get_lan_urls()[0]}")
        return host, port

    def _guest_temp_cleanup_loop(self) -> None:
        while self._running:
            try:
                opts = self.config.get_options()
                ttl_h = int(opts.get("guest_temp_ttl_hours", 0))
                tf = opts.get("guest_temp_folder", "").strip()
                if ttl_h > 0 and tf:
                    tdir = Path(tf)
                    if tdir.exists() and tdir.is_dir():
                        cutoff = time.time() - ttl_h * 3600
                        for item in list(tdir.iterdir()):
                            try:
                                if item.stat().st_mtime < cutoff:
                                    if item.is_dir():
                                        shutil.rmtree(item)
                                    else:
                                        item.unlink()
                            except Exception:
                                continue
            except Exception:
                pass
            for _ in range(90):
                if not self._running:
                    return
                time.sleep(10)

    def stop(self) -> None:
        if not self._running:
            return
        self._running = False
        if self._httpd:
            try:
                self._httpd.shutdown()
                self._httpd.server_close()
            except Exception:
                pass
            self._httpd = None
        self.state.log("SERVER", "system", "local", "Stopped")
