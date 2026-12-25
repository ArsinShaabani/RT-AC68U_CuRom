"""Configuration, authentication, network detection, and shared-folder management for ArsinLocalShare."""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import secrets
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Any, Dict, List, Optional

BASE_DIR = Path(__file__).resolve().parent.parent
if sys.platform != "win32" and Path("/etc").is_dir():
    DEFAULT_CONFIG_PATH = Path(
        os.environ.get("ARSIN_SHARE_CONFIG", "/etc/arsinlocalshare/config.json")
    )
else:
    DEFAULT_CONFIG_PATH = BASE_DIR / "config.json"
APP_NAME = "ArsinLocalShare"
APP_VERSION = "2.2.0-RT-AC68U"


def hash_password(password: str, salt: Optional[str] = None) -> str:
    """Hash a password with PBKDF2-HMAC-SHA256."""
    if salt is None:
        salt = secrets.token_hex(16)
    dk = hashlib.pbkdf2_hmac(
        "sha256", password.encode("utf-8"), salt.encode("utf-8"), 200_000
    )
    return f"pbkdf2_sha256${salt}${dk.hex()}"


def verify_password(password: str, stored_hash: str) -> bool:
    """Verify a plaintext password against a stored PBKDF2 hash."""
    try:
        algo, salt, _expected_hex = stored_hash.split("$", 2)
        if algo != "pbkdf2_sha256":
            return False
        candidate = hash_password(password, salt)
        return hmac.compare_digest(candidate, stored_hash)
    except Exception:
        return False


_VPN_KEYWORDS = (
    "tun", "tap", "vpn", "wintun", "wireguard", "sing-tun", "sing-box",
    "v2ray", "nekoray", "clash", "openvpn", "tailscale", "zerotier",
    "warp", "nord", "expressvpn", "proton", "cisco", "forti", "outline",
    "hiddify", "mihomo", "proxy", "tunnel",
)
_VIRTUAL_KEYWORDS = (
    "vethernet", "hyper-v", "vmware", "virtualbox", "vbox", "wsl",
    "docker", "virtual", "loopback", "bluetooth",
)
_WIFI_KEYWORDS = ("wi-fi", "wifi", "wireless", "wlan", "802.11")
_ETHERNET_KEYWORDS = ("ethernet", "lan", "gbe", "gigabit", "realtek", "intel(r) ethernet", "pci")


def _classify_interface(ip: str, alias: str, desc: str, hardware: bool, status: str) -> Dict[str, Any]:
    text = f"{alias} {desc}".lower()
    is_vpn = any(k in text for k in _VPN_KEYWORDS) or ip.startswith("198.18.") or ip.startswith("198.19.")
    is_virtual = (not hardware) and any(k in text for k in _VIRTUAL_KEYWORDS)
    is_hotspot = "local area connection*" in alias.lower() or ip.startswith("192.168.137.")
    is_wifi = any(k in text for k in _WIFI_KEYWORDS)
    is_eth = any(k in text for k in _ETHERNET_KEYWORDS)

    if is_vpn:
        kind, icon, tag, score = "vpn", "🔒", "VPN", 5
    elif is_virtual:
        kind, icon, tag, score = "virtual", "🖥️", "مجازی", 15
    elif hardware and is_wifi:
        kind, icon, tag, score = "wifi", "📶", "Wi-Fi", 100
    elif hardware and is_eth:
        kind, icon, tag, score = "ethernet", "🔌", "LAN", 98
    elif hardware:
        kind, icon, tag, score = "lan", "🌐", "LAN", 90
    elif is_hotspot:
        kind, icon, tag, score = "hotspot", "📡", "Hotspot", 60
    elif is_wifi:
        kind, icon, tag, score = "wifi", "📶", "Wi-Fi", 80
    elif is_eth:
        kind, icon, tag, score = "ethernet", "🔌", "LAN", 78
    else:
        kind, icon, tag, score = "other", "🌐", "شبکه", 40

    if ip.startswith("192.168.") and not is_hotspot and not is_vpn:
        score += 5
    elif ip.startswith("10.") and not is_vpn:
        score += 3
    if status and status.lower() != "up":
        score -= 20

    label_name = alias or desc or ip
    return {
        "ip": ip,
        "alias": alias,
        "desc": desc,
        "hardware": bool(hardware),
        "status": status or "Up",
        "kind": kind,
        "icon": icon,
        "tag": tag,
        "score": score,
        "label": f"{icon} {label_name} — {ip} [{tag}]",
    }


def get_network_interfaces() -> List[Dict[str, Any]]:
    """Enumerate active IPv4 network interfaces with smart Wi-Fi/LAN vs VPN/Virtual classification."""
    interfaces: List[Dict[str, Any]] = []
    seen_ips = set()

    if sys.platform == "win32":
        ps_script = (
            "Get-NetIPAddress -AddressFamily IPv4 | "
            "Where-Object { $_.IPAddress -ne '127.0.0.1' -and $_.IPAddress -notlike '169.254.*' } | "
            "ForEach-Object { "
            "$a = Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -ErrorAction SilentlyContinue; "
            "[PSCustomObject]@{ "
            "IP=$_.IPAddress; "
            "Alias=$_.InterfaceAlias; "
            "Desc=if($a){$a.InterfaceDescription}else{''}; "
            "Status=if($a){[string]$a.Status}else{'Up'}; "
            "Phys=if($a){[bool]$a.HardwareInterface}else{$false} "
            "} } | ConvertTo-Json -Compress"
        )
        try:
            proc = subprocess.run(
                ["powershell", "-NoProfile", "-Command", ps_script],
                capture_output=True,
                text=True,
                timeout=4,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            )
            out = (proc.stdout or "").strip()
            if out:
                raw = json.loads(out)
                rows = raw if isinstance(raw, list) else [raw]
                for row in rows:
                    ip = str(row.get("IP", "")).strip()
                    if not ip or ip in seen_ips:
                        continue
                    seen_ips.add(ip)
                    interfaces.append(
                        _classify_interface(
                            ip=ip,
                            alias=str(row.get("Alias") or ""),
                            desc=str(row.get("Desc") or ""),
                            hardware=bool(row.get("Phys", False)),
                            status=str(row.get("Status") or "Up"),
                        )
                    )
        except Exception:
            pass
    else:
        # Linux / OpenWrt native interface discovery via `ip -4 -o addr show`
        try:
            proc = subprocess.run(
                ["ip", "-4", "-o", "addr", "show", "up"],
                capture_output=True,
                text=True,
                timeout=3,
            )
            for line in (proc.stdout or "").splitlines():
                parts = line.split()
                if len(parts) < 4:
                    continue
                iface = parts[1].rstrip(":")
                cidr = ""
                for idx, tok in enumerate(parts):
                    if tok == "inet" and idx + 1 < len(parts):
                        cidr = parts[idx + 1]
                        break
                ip = cidr.split("/")[0].strip()
                if not ip or ip.startswith("127.") or ip.startswith("169.254.") or ip in seen_ips:
                    continue
                seen_ips.add(ip)
                is_hw = iface.startswith(("br-lan", "eth", "wlan", "phy", "lan"))
                info = _classify_interface(ip, iface, iface, is_hw, "Up")
                if iface == "br-lan":
                    info["score"] = 120
                    info["kind"] = "lan"
                    info["icon"] = "🏠"
                    info["tag"] = "Router LAN"
                    info["label"] = f"🏠 Router LAN (br-lan) — {ip}"
                interfaces.append(info)
        except Exception:
            pass

    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = info[4][0]
            if ip and not ip.startswith("127.") and not ip.startswith("169.254.") and ip not in seen_ips:
                seen_ips.add(ip)
                interfaces.append(_classify_interface(ip, "Network", "", False, "Up"))
    except Exception:
        pass

    interfaces.sort(key=lambda x: (-x["score"], x["ip"]))
    if not interfaces:
        interfaces.append(
            {
                "ip": "127.0.0.1",
                "alias": "Localhost",
                "desc": "Loopback",
                "hardware": False,
                "status": "Up",
                "kind": "other",
                "icon": "🌐",
                "tag": "Local",
                "score": 0,
                "label": "🌐 Localhost — 127.0.0.1",
            }
        )
    return interfaces


def get_lan_ips(preferred_ip: str = "auto") -> List[str]:
    """Return active LAN IPv4 addresses, prioritizing real physical Wi-Fi/LAN (or user's chosen IP)."""
    ifaces = get_network_interfaces()
    ips = [x["ip"] for x in ifaces]
    if preferred_ip and preferred_ip != "auto" and preferred_ip in ips:
        ips.remove(preferred_ip)
        ips.insert(0, preferred_ip)
    return ips or ["127.0.0.1"]


def get_windows_autostart() -> bool:
    """Check if ArsinLocalShare is registered in Windows Startup."""
    if sys.platform != "win32":
        return False
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Run", 0, winreg.KEY_READ) as key:
            winreg.QueryValueEx(key, APP_NAME)
            return True
    except Exception:
        return False


def set_windows_autostart(enabled: bool, launcher_path: Optional[Path] = None) -> None:
    """Enable or disable automatic startup on Windows login."""
    if sys.platform != "win32":
        return
    import winreg
    key_path = r"Software\Microsoft\Windows\CurrentVersion\Run"
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key_path, 0, winreg.KEY_SET_VALUE) as key:
        if enabled:
            target = launcher_path or (BASE_DIR / "ArsinLocalShare.pyw")
            pyw = Path(sys.executable).with_name("pythonw.exe")
            exe = str(pyw) if pyw.exists() else sys.executable
            winreg.SetValueEx(key, APP_NAME, 0, winreg.REG_SZ, f'"{exe}" "{target}"')
        else:
            try:
                winreg.DeleteValue(key, APP_NAME)
            except FileNotFoundError:
                pass


class ConfigManager:
    """Thread-safe persistent configuration manager."""

    def __init__(self, config_path: Path = DEFAULT_CONFIG_PATH) -> None:
        self.config_path = config_path
        self._lock = threading.RLock()
        self.data: Dict[str, Any] = {}
        self.load()

    def _default_config(self) -> Dict[str, Any]:
        if sys.platform != "win32" and Path("/etc/openwrt_release").exists():
            for d in ("/srv/share", "/srv/guest", "/tmp/arsin_guest_temp"):
                try:
                    Path(d).mkdir(parents=True, exist_ok=True)
                except Exception:
                    pass
            usb_root = Path("/mnt/usb")
            shares = [
                {
                    "id": "share_usb",
                    "name": "USB Storage (فلش مموری)",
                    "path": "/mnt/usb",
                    "writable": True,
                },
                {
                    "id": "share_downloads",
                    "name": "Downloads (دانلودها / Aria2)",
                    "path": "/mnt/usb/downloads",
                    "writable": True,
                },
                {
                    "id": "share_shop",
                    "name": "Repair Shop (نرم‌افزارها و درایورها)",
                    "path": "/mnt/usb/shop",
                    "writable": True,
                },
                {
                    "id": "share_pxe",
                    "name": "PXE OS Images (ایمیج‌های بوت شبکه)",
                    "path": "/mnt/usb/pxe",
                    "writable": True,
                },
                {
                    "id": "share_roms",
                    "name": "Retro ROMs (رام بازی‌ها)",
                    "path": "/mnt/usb/roms",
                    "writable": True,
                },
                {
                    "id": "share_internal",
                    "name": "Router Storage (حافظه داخلی روتر)",
                    "path": "/srv/share",
                    "writable": True,
                },
            ]
            guest_dir = "/mnt/usb/guest" if (usb_root / "guest").exists() else "/srv/guest"
            guest_tmp = "/mnt/usb/guest_temp" if (usb_root / "guest_temp").exists() else "/tmp/arsin_guest_temp"
            return {
                "server_name": "ArsinLocalShare — RT-AC68U CuRom v2",
                "host": "0.0.0.0",
                "port": 8080,
                "preferred_ip": "auto",
                "secret_key": secrets.token_hex(32),
                "default_lang": "fa",
                "allow_clipboard": True,
                "use_trash": True,
                "read_only_lock": False,
                "max_upload_mb": 0,
                "guest_enabled": True,
                "guest_folder": guest_dir,
                "guest_writable": False,
                "guest_temp_folder": guest_tmp,
                "guest_temp_ttl_hours": 24,
                "hidden_folders": ["$RECYCLE.BIN", "System Volume Information", ".arsin_trash", "arcade"],
                "share_links": [],
                "shares": shares,
                "users": [
                    {
                        "username": "admin",
                        "password_hash": hash_password("admin123"),
                        "role": "admin",
                        "can_write": True,
                        "created_at": int(time.time()),
                    }
                ],
            }

        default_share = Path.home() / "Downloads"
        if not default_share.exists():
            default_share = Path.home()
        return {
            "server_name": APP_NAME,
            "host": "0.0.0.0",
            "port": 8080,
            "preferred_ip": "auto",
            "secret_key": secrets.token_hex(32),
            "default_lang": "fa",
            "allow_clipboard": True,
            "use_trash": True,
            "read_only_lock": False,
            "max_upload_mb": 0,  # 0 = unlimited
            "guest_enabled": True,
            "guest_folder": str(default_share),
            "guest_writable": False,
            "guest_temp_folder": str(BASE_DIR / "GuestTemp"),
            "guest_temp_ttl_hours": 24,  # 0 = never auto-delete
            "hidden_folders": ["$RECYCLE.BIN", "System Volume Information", ".arsin_trash"],
            "share_links": [],
            "shares": [
                {
                    "id": "share_1",
                    "name": "Downloads",
                    "path": str(default_share),
                    "writable": True,
                }
            ],
            "users": [
                {
                    "username": "admin",
                    "password_hash": hash_password("admin123"),
                    "role": "admin",
                    "can_write": True,
                    "created_at": int(time.time()),
                }
            ],
        }

    def load(self) -> None:
        with self._lock:
            if not self.config_path.exists():
                self.data = self._default_config()
                self.save()
                return
            try:
                raw = json.loads(self.config_path.read_text(encoding="utf-8"))
                defaults = self._default_config()
                for k, v in defaults.items():
                    raw.setdefault(k, v)
                if raw.get("server_name") == "LanShare Pro":
                    raw["server_name"] = APP_NAME
                self.data = raw
            except Exception:
                self.data = self._default_config()
                self.save()

    def save(self) -> None:
        with self._lock:
            self.config_path.parent.mkdir(parents=True, exist_ok=True)
            tmp = self.config_path.with_suffix(".tmp")
            tmp.write_text(
                json.dumps(self.data, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            os.replace(tmp, self.config_path)

    # --- Server settings ---
    @property
    def port(self) -> int:
        with self._lock:
            return int(self.data.get("port", 8080))

    def set_port(self, port: int) -> None:
        with self._lock:
            self.data["port"] = max(1024, min(65535, int(port)))
            self.save()

    @property
    def host(self) -> str:
        with self._lock:
            return str(self.data.get("host", "0.0.0.0"))

    @property
    def preferred_ip(self) -> str:
        with self._lock:
            return str(self.data.get("preferred_ip", "auto"))

    def set_preferred_ip(self, ip: str) -> None:
        with self._lock:
            self.data["preferred_ip"] = (ip or "auto").strip()
            self.save()

    def get_active_ips(self) -> List[str]:
        return get_lan_ips(self.preferred_ip)

    def get_lan_urls(self) -> List[str]:
        p = self.port
        return [f"http://{ip}:{p}" for ip in self.get_active_ips()]

    @property
    def secret_key(self) -> str:
        with self._lock:
            return str(self.data.get("secret_key", ""))

    @property
    def server_name(self) -> str:
        with self._lock:
            return str(self.data.get("server_name", APP_NAME))

    def update_options(self, **kwargs: Any) -> Dict[str, Any]:
        allowed = {
            "server_name", "use_trash", "read_only_lock", "max_upload_mb",
            "allow_clipboard", "guest_enabled", "guest_folder", "guest_writable",
            "guest_temp_folder", "guest_temp_ttl_hours", "hidden_folders",
        }
        with self._lock:
            for k, v in kwargs.items():
                if k in allowed:
                    if k in ("use_trash", "read_only_lock", "allow_clipboard", "guest_enabled", "guest_writable"):
                        self.data[k] = bool(v)
                    elif k in ("max_upload_mb", "guest_temp_ttl_hours"):
                        self.data[k] = max(0, int(v))
                    elif k == "hidden_folders":
                        if isinstance(v, str):
                            raw_list = [x.strip() for x in v.replace("\r", "\n").replace(",", "\n").split("\n") if x.strip()]
                        elif isinstance(v, list):
                            raw_list = [str(x).strip() for x in v if str(x).strip()]
                        else:
                            raw_list = []
                        # Deduplicate preserving order
                        seen_h = set()
                        clean_h = []
                        for item in raw_list:
                            if item.lower() not in seen_h:
                                seen_h.add(item.lower())
                                clean_h.append(item[:120])
                        self.data[k] = clean_h
                    elif k == "server_name":
                        val = str(v).strip()
                        if val:
                            self.data[k] = val[:40]
                    elif k in ("guest_folder", "guest_temp_folder"):
                        val = str(v).strip()
                        if val:
                            p = Path(val).expanduser()
                            if k == "guest_temp_folder":
                                p.mkdir(parents=True, exist_ok=True)
                            self.data[k] = str(p.resolve())
            self.save()
            return self.get_options()

    def get_options(self) -> Dict[str, Any]:
        with self._lock:
            return {
                "server_name": self.server_name,
                "use_trash": bool(self.data.get("use_trash", True)),
                "read_only_lock": bool(self.data.get("read_only_lock", False)),
                "max_upload_mb": int(self.data.get("max_upload_mb", 0)),
                "allow_clipboard": bool(self.data.get("allow_clipboard", True)),
                "guest_enabled": bool(self.data.get("guest_enabled", True)),
                "guest_folder": str(self.data.get("guest_folder", "")),
                "guest_writable": bool(self.data.get("guest_writable", False)),
                "guest_temp_folder": str(self.data.get("guest_temp_folder", str(BASE_DIR / "GuestTemp"))),
                "guest_temp_ttl_hours": int(self.data.get("guest_temp_ttl_hours", 24)),
                "hidden_folders": list(self.data.get("hidden_folders", ["$RECYCLE.BIN", "System Volume Information", ".arsin_trash"])),
            }

    def list_guest_shares(self) -> List[Dict[str, Any]]:
        """Return virtual share entries visible to guest sessions only."""
        opts = self.get_options()
        out: List[Dict[str, Any]] = []
        gf = opts.get("guest_folder", "").strip()
        if gf and Path(gf).exists() and Path(gf).is_dir():
            out.append(
                {
                    "id": "guest_main",
                    "name": "پوشه مهمان (Guest)",
                    "path": str(Path(gf).resolve()),
                    "writable": bool(opts.get("guest_writable", False)),
                }
            )
        tf = opts.get("guest_temp_folder", "").strip()
        if tf:
            tp = Path(tf)
            try:
                tp.mkdir(parents=True, exist_ok=True)
                out.append(
                    {
                        "id": "guest_temp",
                        "name": "داده‌های موقت مهمان (Temp)",
                        "path": str(tp.resolve()),
                        "writable": True,
                    }
                )
            except Exception:
                pass
        return out

    # --- Shares ---
    def list_shares(self) -> List[Dict[str, Any]]:
        with self._lock:
            return [dict(s) for s in self.data.get("shares", [])]

    def get_share(self, share_id: str) -> Optional[Dict[str, Any]]:
        if share_id in ("guest_main", "guest_temp"):
            for s in self.list_guest_shares():
                if s["id"] == share_id:
                    return dict(s)
            return None
        with self._lock:
            for s in self.data.get("shares", []):
                if s["id"] == share_id:
                    return dict(s)
            return None

    def add_share(self, path: str, name: Optional[str] = None, writable: bool = True) -> Dict[str, Any]:
        p = Path(path).resolve()
        if not p.exists() or not p.is_dir():
            raise ValueError(f"Directory does not exist: {path}")
        with self._lock:
            shares = self.data.setdefault("shares", [])
            for existing in shares:
                if Path(existing["path"]).resolve() == p:
                    existing["writable"] = bool(writable)
                    if name:
                        existing["name"] = name.strip()
                    self.save()
                    return dict(existing)
            share_id = f"share_{secrets.token_hex(4)}"
            display_name = (name or p.name or str(p)).strip()
            entry = {
                "id": share_id,
                "name": display_name,
                "path": str(p),
                "writable": bool(writable),
            }
            shares.append(entry)
            self.save()
            return dict(entry)

    def remove_share(self, share_id: str) -> bool:
        with self._lock:
            shares = self.data.get("shares", [])
            before = len(shares)
            self.data["shares"] = [s for s in shares if s["id"] != share_id]
            if len(self.data["shares"]) != before:
                self.save()
                return True
            return False

    def toggle_share_writable(self, share_id: str, writable: Optional[bool] = None) -> Optional[Dict[str, Any]]:
        with self._lock:
            for s in self.data.get("shares", []):
                if s["id"] == share_id:
                    s["writable"] = (not s.get("writable", True)) if writable is None else bool(writable)
                    self.save()
                    return dict(s)
            return None

    # --- Temporary Guest Share Links ---
    def list_share_links(self) -> List[Dict[str, Any]]:
        now = int(time.time())
        with self._lock:
            links = self.data.get("share_links", [])
            active = [lk for lk in links if lk.get("expires_at", 0) == 0 or lk["expires_at"] > now]
            if len(active) != len(links):
                self.data["share_links"] = active
                self.save()
            return [
                {
                    "code": lk["code"],
                    "share_id": lk["share_id"],
                    "path": lk["path"],
                    "name": lk["name"],
                    "is_dir": bool(lk.get("is_dir", False)),
                    "created_by": lk.get("created_by", ""),
                    "expires_at": lk.get("expires_at", 0),
                    "downloads": lk.get("downloads", 0),
                    "max_downloads": lk.get("max_downloads", 0),
                    "has_pin": bool(lk.get("pin_hash")),
                }
                for lk in active
            ]

    def create_share_link(
        self,
        share_id: str,
        rel_path: str,
        name: str,
        is_dir: bool,
        created_by: str,
        hours: int = 24,
        max_downloads: int = 0,
        pin: str = "",
    ) -> Dict[str, Any]:
        code = secrets.token_urlsafe(6).replace("-", "").replace("_", "")[:8]
        expires_at = int(time.time()) + max(1, int(hours)) * 3600 if hours > 0 else 0
        entry = {
            "code": code,
            "share_id": share_id,
            "path": rel_path,
            "name": name,
            "is_dir": bool(is_dir),
            "created_by": created_by,
            "expires_at": expires_at,
            "downloads": 0,
            "max_downloads": max(0, int(max_downloads)),
            "pin_hash": hash_password(pin.strip()) if pin and pin.strip() else "",
        }
        with self._lock:
            self.data.setdefault("share_links", []).insert(0, entry)
            self.save()
        return {k: v for k, v in entry.items() if k != "pin_hash"} | {"has_pin": bool(entry["pin_hash"])}

    def get_share_link(self, code: str) -> Optional[Dict[str, Any]]:
        now = int(time.time())
        with self._lock:
            for lk in self.data.get("share_links", []):
                if lk["code"] == code:
                    if lk.get("expires_at", 0) and lk["expires_at"] < now:
                        return None
                    if lk.get("max_downloads", 0) and lk.get("downloads", 0) >= lk["max_downloads"]:
                        return None
                    return dict(lk)
        return None

    def increment_share_link_download(self, code: str) -> None:
        with self._lock:
            for lk in self.data.get("share_links", []):
                if lk["code"] == code:
                    lk["downloads"] = lk.get("downloads", 0) + 1
                    self.save()
                    return

    def delete_share_link(self, code: str) -> bool:
        with self._lock:
            links = self.data.get("share_links", [])
            before = len(links)
            self.data["share_links"] = [lk for lk in links if lk["code"] != code]
            if len(self.data["share_links"]) != before:
                self.save()
                return True
            return False

    # --- Users ---
    def list_users(self) -> List[Dict[str, Any]]:
        with self._lock:
            return [
                {
                    "username": u["username"],
                    "role": u.get("role", "user"),
                    "can_write": bool(u.get("can_write", True)),
                    "created_at": u.get("created_at", 0),
                }
                for u in self.data.get("users", [])
            ]

    def authenticate(self, username: str, password: str) -> Optional[Dict[str, Any]]:
        username = username.strip()
        with self._lock:
            for u in self.data.get("users", []):
                if u["username"].lower() == username.lower():
                    if verify_password(password, u["password_hash"]):
                        return {
                            "username": u["username"],
                            "role": u.get("role", "user"),
                            "can_write": bool(u.get("can_write", True)),
                        }
                    return None
            return None

    def upsert_user(
        self,
        username: str,
        password: Optional[str] = None,
        role: str = "user",
        can_write: bool = True,
    ) -> Dict[str, Any]:
        username = username.strip()
        if not username or len(username) < 2:
            raise ValueError("Username must be at least 2 characters")
        if role not in ("admin", "user"):
            role = "user"
        with self._lock:
            users = self.data.setdefault("users", [])
            for u in users:
                if u["username"].lower() == username.lower():
                    if password:
                        u["password_hash"] = hash_password(password)
                    u["role"] = role
                    u["can_write"] = bool(can_write)
                    self.save()
                    return {
                        "username": u["username"],
                        "role": u["role"],
                        "can_write": u["can_write"],
                    }
            if not password or len(password) < 4:
                raise ValueError("Password must be at least 4 characters")
            entry = {
                "username": username,
                "password_hash": hash_password(password),
                "role": role,
                "can_write": bool(can_write),
                "created_at": int(time.time()),
            }
            users.append(entry)
            self.save()
            return {
                "username": entry["username"],
                "role": entry["role"],
                "can_write": entry["can_write"],
            }

    def delete_user(self, username: str) -> bool:
        with self._lock:
            users = self.data.get("users", [])
            admins = [u for u in users if u.get("role") == "admin"]
            target = next((u for u in users if u["username"].lower() == username.lower()), None)
            if not target:
                return False
            if target.get("role") == "admin" and len(admins) <= 1:
                raise ValueError("Cannot delete the last admin account")
            self.data["users"] = [u for u in users if u is not target]
            self.save()
            return True
