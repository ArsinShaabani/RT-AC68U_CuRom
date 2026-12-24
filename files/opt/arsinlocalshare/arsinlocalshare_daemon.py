#!/usr/bin/env python3
"""ArsinLocalShare — Headless OpenWrt Router Daemon (RT-AC68U_CuRom)."""

from __future__ import annotations

import os
import signal
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from core.config import ConfigManager
from core.server import LanShareServer


def ensure_base_dirs() -> None:
    """Create baseline router share directories so first boot works even without USB."""
    for path in (
        "/etc/arsinlocalshare",
        "/srv/share",
        "/srv/guest",
        "/tmp/arsin_guest_temp",
        "/mnt/usb",
        "/mnt/usb/shared",
        "/mnt/usb/downloads",
        "/mnt/usb/roms",
        "/mnt/usb/guest",
        "/mnt/usb/guest_temp",
    ):
        try:
            os.makedirs(path, exist_ok=True)
        except OSError:
            pass


def main() -> int:
    ensure_base_dirs()
    cfg_path = Path(
        os.environ.get("ARSIN_SHARE_CONFIG", "/etc/arsinlocalshare/config.json")
    )
    config = ConfigManager(cfg_path)

    def _on_log(entry: dict) -> None:
        print(
            f"[ArsinLocalShare] {entry.get('time')} {entry.get('action')} "
            f"user={entry.get('user')} ip={entry.get('ip')} {entry.get('detail')}",
            flush=True,
        )

    server = LanShareServer(config, on_log=_on_log)
    stop_flag = {"stop": False}

    def _handle_signal(signum: int, _frame: object) -> None:
        stop_flag["stop"] = True

    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    host, port = server.start()
    print(f"[ArsinLocalShare] Listening on http://{host}:{port}", flush=True)

    try:
        while not stop_flag["stop"] and server.is_running:
            time.sleep(1.0)
    finally:
        server.stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
