"""Retro (Windows 7 / IE8-11 / Legacy Browser) server-side rendered HTML interface for LanShare Pro.

Zero ES6, zero CSS variables, zero Flexbox/Grid — pure classic HTML + standard forms
so it works reliably on Windows 7 IE/Chrome/Firefox, old Android/iOS, and low-end devices.
"""

from __future__ import annotations

import html
import os
import re
import secrets
import shutil
import urllib.parse
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from core.server import CHUNK_SIZE, classify_file, sanitize_filename

RETRO_CSS = """
body {
  font-family: Tahoma, Arial, sans-serif;
  font-size: 13px;
  background-color: #e6ecf2;
  color: #1a2433;
  margin: 0;
  padding: 0;
  direction: rtl;
}
a { color: #0b5ed7; text-decoration: none; }
a:hover { text-decoration: underline; }
.topbar {
  background-color: #1d3557;
  color: #ffffff;
  padding: 10px 16px;
  border-bottom: 3px solid #38bdf8;
}
.topbar a { color: #90e0ef; margin-left: 12px; font-weight: bold; }
.wrap {
  max-width: 1040px;
  margin: 14px auto;
  padding: 0 12px;
}
.box {
  background-color: #ffffff;
  border: 1px solid #b8c7d9;
  padding: 12px 14px;
  margin-bottom: 12px;
}
.box-title {
  font-size: 14px;
  font-weight: bold;
  color: #1d3557;
  border-bottom: 1px solid #d9e2ec;
  padding-bottom: 6px;
  margin-bottom: 10px;
}
.tabs a {
  display: inline-block;
  padding: 5px 11px;
  margin: 2px 0 2px 6px;
  background-color: #eef3f8;
  border: 1px solid #b8c7d9;
  color: #1d3557;
  font-weight: bold;
}
.tabs a.active {
  background-color: #1d3557;
  color: #ffffff;
  border-color: #1d3557;
}
table.files {
  width: 100%;
  border-collapse: collapse;
  background-color: #ffffff;
}
table.files th {
  background-color: #d9e4f1;
  color: #102a43;
  text-align: right;
  padding: 7px 8px;
  border: 1px solid #b8c7d9;
  font-size: 12px;
}
table.files td {
  padding: 6px 8px;
  border: 1px solid #d9e2ec;
  vertical-align: middle;
}
table.files tr:hover td { background-color: #f4f8fc; }
.btn {
  display: inline-block;
  padding: 4px 10px;
  font-family: Tahoma, Arial, sans-serif;
  font-size: 12px;
  background-color: #eef3f8;
  border: 1px solid #8fa4bd;
  color: #102a43;
  cursor: pointer;
}
.btn-primary {
  background-color: #1d6fa5;
  border-color: #14507a;
  color: #ffffff;
  font-weight: bold;
}
.btn-danger {
  background-color: #c92a2a;
  border-color: #9b1c1c;
  color: #ffffff;
}
.inp {
  padding: 5px 7px;
  border: 1px solid #8fa4bd;
  font-family: Tahoma, Arial, sans-serif;
  font-size: 13px;
  background-color: #ffffff;
  color: #111111;
}
.msg-ok {
  background-color: #d3f9d8;
  border: 1px solid #40c057;
  color: #2b8a3e;
  padding: 8px 10px;
  margin-bottom: 10px;
}
.msg-err {
  background-color: #ffe3e3;
  border: 1px solid #fa5252;
  color: #c92a2a;
  padding: 8px 10px;
  margin-bottom: 10px;
}
.muted { color: #5c6f82; font-size: 11px; }
.ltr { direction: ltr; text-align: left; }
"""


def _esc(s: Any) -> str:
    return html.escape(str(s), quote=True)


def _fmt_size(size: int) -> str:
    if not size:
        return "0 B"
    units = ["B", "KB", "MB", "GB", "TB"]
    v = float(size)
    idx = 0
    while v >= 1024 and idx < len(units) - 1:
        v /= 1024.0
        idx += 1
    return f"{int(v) if idx == 0 else round(v, 1)} {units[idx]}"


def _fmt_time(ts: int) -> str:
    if not ts:
        return "-"
    return datetime.fromtimestamp(ts).strftime("%Y-%m-%d %H:%M")


def _icon(kind: str) -> str:
    return {
        "folder": "[پوشه]",
        "video": "[ویدئو]",
        "audio": "[صوت]",
        "image": "[تصویر]",
        "pdf": "[PDF]",
        "text": "[متن]",
        "archive": "[آرشیو]",
    }.get(kind, "[فایل]")


def _layout(title: str, body_html: str, user: Optional[Dict[str, Any]] = None) -> bytes:
    nav = ""
    if user:
        nav = (
            f'<div class="topbar">'
            f'<table width="100%" cellpadding="0" cellspacing="0"><tr>'
            f'<td align="right"><strong>ArsinLocalShare — نسخه رترو (سازگار با ویندوز ۷)</strong>'
            f' &nbsp;|&nbsp; <a href="/retro">فایل‌ها</a>'
            f' <a href="/retro/clipboard">کلیپ‌بورد شبکه</a>'
            f' <a href="/">نسخه مدرن</a></td>'
            f'<td align="left">کاربر: <strong>{_esc(user["username"])}</strong>'
            f' &nbsp; <a href="/retro/logout">خروج</a></td>'
            f'</tr></table></div>'
        )
    doc = (
        '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN" '
        '"http://www.w3.org/TR/html4/loose.dtd">\n'
        '<html lang="fa" dir="rtl">\n<head>\n'
        '<meta http-equiv="Content-Type" content="text/html; charset=utf-8">\n'
        '<meta http-equiv="X-UA-Compatible" content="IE=edge">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1.0">\n'
        f'<title>{_esc(title)} — ArsinLocalShare (Retro)</title>\n'
        f'<style type="text/css">{RETRO_CSS}</style>\n'
        '</head>\n<body>\n'
        f'{nav}\n'
        f'<div class="wrap">{body_html}</div>\n'
        '</body>\n</html>'
    )
    return doc.encode("utf-8")


def render_login(server_name: str, error: str = "", guest_enabled: bool = True) -> bytes:
    err_html = f'<div class="msg-err">{_esc(error)}</div>' if error else ""
    guest_html = ""
    if guest_enabled:
        guest_html = """
        <form method="POST" action="/retro/guest" style="margin-top:10px;">
          <input type="submit" value="ورود به عنوان مهمان (بدون رمز عبور)" class="btn" style="width:100%;padding:7px;background-color:#d3f9d8;border-color:#40c057;color:#1b5e20;font-weight:bold;">
        </form>
        """
    body = f"""
    <div style="max-width:380px;margin:50px auto;">
      <div class="box">
        <div class="box-title">{_esc(server_name)} — ورود (نسخه رترو / ویندوز ۷)</div>
        <p class="muted" style="margin-top:0;">این نسخه سبک و بدون اسکریپت‌های سنگین است و در مرورگرهای قدیمی (Internet Explorer / ویندوز ۷ / موبایل‌های قدیمی) بدون مشکل کار می‌کند.</p>
        {err_html}
        <form method="POST" action="/retro/login">
          <table width="100%" cellpadding="4" cellspacing="0">
            <tr>
              <td width="90">نام کاربری:</td>
              <td><input type="text" name="username" class="inp ltr" style="width:94%;" value="admin"></td>
            </tr>
            <tr>
              <td>کلمه عبور:</td>
              <td><input type="password" name="password" class="inp ltr" style="width:94%;"></td>
            </tr>
            <tr>
              <td></td>
              <td style="padding-top:8px;">
                <input type="submit" value="ورود به شبکه محلی" class="btn btn-primary" style="width:100%;padding:7px;">
              </td>
            </tr>
          </table>
        </form>
        {guest_html}
        <div style="margin-top:12px;padding-top:8px;border-top:1px solid #d9e2ec;text-align:center;">
          <a href="/">بازگشت به نسخه مدرن (مرورگرهای جدید)</a>
        </div>
      </div>
    </div>
    """
    return _layout("ورود", body, user=None)


def render_browse(
    state: Any,
    user: Dict[str, Any],
    share_id: str,
    rel_path: str,
    msg: str = "",
    err: str = "",
) -> bytes:
    shares = (
        state.config.list_guest_shares()
        if user.get("role") == "guest"
        else state.config.list_shares()
    )
    if not shares:
        return _layout("فایل‌ها", '<div class="box">هنوز هیچ پوشه‌ای به اشتراک گذاشته نشده است.</div>', user)

    if not share_id or not any(s["id"] == share_id for s in shares):
        share_id = shares[0]["id"]
        rel_path = ""

    share, root, target = state.resolve_path(share_id, rel_path, user=user)
    writable = state.can_write(user, share)
    norm_rel = target.relative_to(root).as_posix()
    if norm_rel == ".":
        norm_rel = ""

    # Share tabs
    tabs_html = '<div class="tabs">'
    for s in shares:
        cls = "active" if s["id"] == share_id else ""
        rw_tag = "R/W" if state.can_write(user, s) else "RO"
        tabs_html += f'<a class="{cls}" href="/retro?share={urllib.parse.quote(s["id"])}">{_esc(s["name"])} ({rw_tag})</a>'
    tabs_html += "</div>"

    # Breadcrumbs
    parts = [p for p in norm_rel.split("/") if p]
    crumbs = f'<a href="/retro?share={urllib.parse.quote(share_id)}"><strong>{_esc(share["name"])}</strong></a>'
    acc = ""
    for p in parts:
        acc = f"{acc}/{p}" if acc else p
        crumbs += f' / <a href="/retro?share={urllib.parse.quote(share_id)}&path={urllib.parse.quote(acc)}">{_esc(p)}</a>'

    # Parent link
    parent_row = ""
    if parts:
        parent_rel = "/".join(parts[:-1])
        parent_row = (
            f'<tr><td colspan="4">'
            f'<a href="/retro?share={urllib.parse.quote(share_id)}&path={urllib.parse.quote(parent_rel)}"><strong>.. (بازگشت به پوشه قبلی)</strong></a>'
            f'</td></tr>'
        )

    # List items
    entries = []
    for entry in os.scandir(target):
        if entry.name == ".arsin_trash":
            continue
        try:
            is_dir = entry.is_dir(follow_symlinks=False)
            st = entry.stat(follow_symlinks=False)
            rel_child = (
                Path(entry.path).resolve().relative_to(root).as_posix()
                if not entry.is_symlink()
                else f"{norm_rel}/{entry.name}".lstrip("/")
            )
            entries.append(
                {
                    "name": entry.name,
                    "path": rel_child,
                    "is_dir": is_dir,
                    "kind": classify_file(entry.name, is_dir),
                    "size": 0 if is_dir else st.st_size,
                    "mtime": int(st.st_mtime),
                }
            )
        except Exception:
            continue
    entries.sort(key=lambda x: (not x["is_dir"], x["name"].lower()))

    rows_html = parent_row
    q_share = urllib.parse.quote(share_id)
    for it in entries:
        q_path = urllib.parse.quote(it["path"])
        if it["is_dir"]:
            link = f'/retro?share={q_share}&path={q_path}'
            action_main = f'<a class="btn" href="/api/zip?share={q_share}&path={q_path}">دانلود ZIP</a>'
        else:
            if it["kind"] in ("video", "audio"):
                link = f'/retro/play?share={q_share}&path={q_path}'
            elif it["kind"] == "image":
                link = f'/retro/view?share={q_share}&path={q_path}'
            elif it["kind"] == "text":
                link = f'/retro/edit?share={q_share}&path={q_path}'
            else:
                link = f'/api/download?share={q_share}&path={q_path}'
            action_main = f'<a class="btn" href="/api/download?share={q_share}&path={q_path}">دانلود</a>'
            if it["kind"] in ("video", "audio"):
                action_main = f'<a class="btn btn-primary" href="/retro/play?share={q_share}&path={q_path}">پخش</a> ' + action_main

        extra_actions = ""
        if writable:
            extra_actions = (
                f' <a class="btn" href="/retro/rename?share={q_share}&path={q_path}">تغییر نام</a>'
                f' <form method="POST" action="/retro/delete" style="display:inline;" onsubmit="return confirm(\'حذف شود؟\');">'
                f'<input type="hidden" name="share" value="{_esc(share_id)}">'
                f'<input type="hidden" name="path" value="{_esc(it["path"])}">'
                f'<input type="hidden" name="back" value="{_esc(norm_rel)}">'
                f'<input type="submit" value="حذف" class="btn btn-danger">'
                f'</form>'
            )

        rows_html += (
            f'<tr>'
            f'<td><span class="muted">{_icon(it["kind"])}</span> <a href="{link}"><strong>{_esc(it["name"])}</strong></a></td>'
            f'<td class="ltr" width="90">{("—" if it["is_dir"] else _fmt_size(it["size"]))}</td>'
            f'<td class="ltr muted" width="125">{_fmt_time(it["mtime"])}</td>'
            f'<td width="240">{action_main}{extra_actions}</td>'
            f'</tr>'
        )

    if not entries and not parent_row:
        rows_html = '<tr><td colspan="4" align="center" class="muted" style="padding:20px;">این پوشه خالی است.</td></tr>'

    alerts = ""
    if msg:
        alerts += f'<div class="msg-ok">{_esc(msg)}</div>'
    if err:
        alerts += f'<div class="msg-err">{_esc(err)}</div>'

    write_tools = ""
    if writable:
        write_tools = f"""
        <div class="box">
          <table width="100%" cellpadding="4" cellspacing="0">
            <tr>
              <td width="58%" valign="top">
                <form method="POST" action="/retro/upload?share={q_share}&path={urllib.parse.quote(norm_rel)}" enctype="multipart/form-data">
                  <strong>آپلود فایل:</strong>
                  <input type="file" name="files" multiple>
                  <input type="submit" value="شروع آپلود" class="btn btn-primary">
                </form>
              </td>
              <td width="42%" valign="top">
                <form method="POST" action="/retro/mkdir">
                  <input type="hidden" name="share" value="{_esc(share_id)}">
                  <input type="hidden" name="path" value="{_esc(norm_rel)}">
                  <strong>پوشه جدید:</strong>
                  <input type="text" name="name" class="inp" style="width:140px;" placeholder="نام پوشه">
                  <input type="submit" value="ایجاد" class="btn">
                </form>
              </td>
            </tr>
          </table>
        </div>
        """

    search_box = f"""
    <div class="box">
      <table width="100%" cellpadding="0" cellspacing="0">
        <tr>
          <td align="right">مسیر فعلی: {crumbs}</td>
          <td align="left">
            <form method="GET" action="/retro/search" style="display:inline;">
              <input type="hidden" name="share" value="{_esc(share_id)}">
              <input type="text" name="q" class="inp" style="width:170px;" placeholder="جستجو در فایل‌ها...">
              <input type="submit" value="جستجو" class="btn">
            </form>
          </td>
        </tr>
      </table>
    </div>
    """

    body = (
        alerts
        + f'<div class="box"><div class="box-title">پوشه‌های اشتراکی</div>{tabs_html}</div>'
        + search_box
        + write_tools
        + '<table class="files">'
        + '<thead><tr><th>نام</th><th>حجم</th><th>تاریخ</th><th>عملیات</th></tr></thead>'
        + f'<tbody>{rows_html}</tbody></table>'
    )
    return _layout(share["name"], body, user)


def render_search(state: Any, user: Dict[str, Any], query: str, share_id: str) -> bytes:
    q_low = query.strip().lower()
    shares = [state.config.get_share(share_id)] if share_id else state.config.list_shares()
    rows = ""
    count = 0
    for s in shares:
        if not s:
            continue
        root = Path(s["path"]).resolve()
        if not root.exists():
            continue
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if not d.startswith(".") and d not in ("$RECYCLE.BIN", "node_modules")]
            cur = Path(dirpath)
            for name in filenames + dirnames:
                if q_low and q_low not in name.lower():
                    continue
                is_dir = name in dirnames
                full = cur / name
                try:
                    rel = full.relative_to(root).as_posix()
                    st = full.stat()
                    kind = classify_file(name, is_dir)
                    qs = urllib.parse.quote(s["id"])
                    qp = urllib.parse.quote(rel)
                    href = f"/retro?share={qs}&path={qp}" if is_dir else (
                        f"/retro/play?share={qs}&path={qp}" if kind in ("video", "audio") else f"/api/download?share={qs}&path={qp}"
                    )
                    rows += (
                        f'<tr><td>{_icon(kind)} <a href="{href}"><strong>{_esc(name)}</strong></a>'
                        f'<div class="muted ltr">{_esc(s["name"])}/{_esc(rel)}</div></td>'
                        f'<td class="ltr" width="90">{("—" if is_dir else _fmt_size(st.st_size))}</td>'
                        f'<td width="120"><a class="btn" href="/api/download?share={qs}&path={qp}">دانلود</a></td></tr>'
                    )
                    count += 1
                except Exception:
                    continue
                if count >= 150:
                    break
            if count >= 150:
                break

    if not rows:
        rows = '<tr><td colspan="3" align="center" class="muted" style="padding:20px;">نتیجه‌ای یافت نشد.</td></tr>'

    body = f"""
    <div class="box">
      <div class="box-title">نتایج جستجو برای «{_esc(query)}» ({count} مورد)</div>
      <a class="btn" href="/retro?share={urllib.parse.quote(share_id)}">بازگشت به فایل‌ها</a>
    </div>
    <table class="files">
      <thead><tr><th>نام و مسیر</th><th>حجم</th><th>عملیات</th></tr></thead>
      <tbody>{rows}</tbody>
    </table>
    """
    return _layout("جستجو", body, user)


def render_media_player(state: Any, user: Dict[str, Any], share_id: str, rel_path: str, host_hdr: str) -> bytes:
    share, _root, target = state.resolve_path(share_id, rel_path)
    kind = classify_file(target.name, False)
    q_share = urllib.parse.quote(share_id)
    q_path = urllib.parse.quote(rel_path)
    stream_url = f"/api/stream?share={q_share}&path={q_path}"
    dl_url = f"/api/download?share={q_share}&path={q_path}"
    sub_url = f"/api/subtitle?share={q_share}&path={q_path}"
    parent_rel = str(Path(rel_path).parent.as_posix())
    if parent_rel == ".":
        parent_rel = ""

    mt = state.make_media_token(share_id, rel_path, user["username"])
    direct_q = urllib.parse.urlencode({"share": share_id, "path": rel_path, "mt": mt})
    direct_vlc_url = f"http://{host_hdr}/api/stream?{direct_q}"

    has_sub = target.with_suffix(".srt").exists() or target.with_suffix(".vtt").exists()
    track_tag = f'<track kind="subtitles" srclang="fa" label="فارسی" src="{sub_url}" default>' if has_sub else ""

    if kind == "audio":
        player_html = f'<audio controls autoplay style="width:100%;"><source src="{stream_url}"></audio>'
    else:
        player_html = (
            f'<video controls autoplay style="width:100%;max-height:520px;background:#000;">'
            f'<source src="{stream_url}">{track_tag}</video>'
        )

    body = f"""
    <div class="box">
      <div class="box-title">پخش رسانه: {_esc(target.name)}</div>
      <div style="margin-bottom:10px;">
        <a class="btn" href="/retro?share={q_share}&path={urllib.parse.quote(parent_rel)}">بازگشت به پوشه</a>
        <a class="btn btn-primary" href="{dl_url}">دانلود فایل ({_fmt_size(target.stat().st_size)})</a>
      </div>
      {player_html}
      <div style="margin-top:12px;padding-top:10px;border-top:1px solid #d9e2ec;">
        <strong>لینک مستقیم پخش برای VLC / PotPlayer / MPC-HC (مناسب ویندوز ۷):</strong><br>
        <input type="text" class="inp ltr" style="width:96%;margin-top:5px;" value="{_esc(direct_vlc_url)}" readonly onclick="this.select();">
      </div>
    </div>
    """
    return _layout(target.name, body, user)


def render_image_view(state: Any, user: Dict[str, Any], share_id: str, rel_path: str) -> bytes:
    _share, _root, target = state.resolve_path(share_id, rel_path)
    q_share = urllib.parse.quote(share_id)
    q_path = urllib.parse.quote(rel_path)
    parent_rel = str(Path(rel_path).parent.as_posix())
    if parent_rel == ".":
        parent_rel = ""
    body = f"""
    <div class="box">
      <div class="box-title">تصویر: {_esc(target.name)}</div>
      <div style="margin-bottom:10px;">
        <a class="btn" href="/retro?share={q_share}&path={urllib.parse.quote(parent_rel)}">بازگشت به پوشه</a>
        <a class="btn btn-primary" href="/api/download?share={q_share}&path={q_path}">دانلود تصویر</a>
      </div>
      <div align="center">
        <img src="/api/stream?share={q_share}&path={q_path}" alt="{_esc(target.name)}" style="max-width:100%;border:1px solid #b8c7d9;">
      </div>
    </div>
    """
    return _layout(target.name, body, user)


def render_text_edit(state: Any, user: Dict[str, Any], share_id: str, rel_path: str, saved: bool = False) -> bytes:
    share, _root, target = state.resolve_path(share_id, rel_path)
    writable = state.can_write(user, share)
    raw = target.read_bytes()
    text = raw.decode("utf-8", errors="replace")
    q_share = urllib.parse.quote(share_id)
    parent_rel = str(Path(rel_path).parent.as_posix())
    if parent_rel == ".":
        parent_rel = ""
    ok_box = '<div class="msg-ok">تغییرات با موفقیت ذخیره شد.</div>' if saved else ""
    save_btn = '<input type="submit" value="ذخیره تغییرات" class="btn btn-primary">' if writable else '<span class="muted">(فقط خواندنی)</span>'
    body = f"""
    {ok_box}
    <div class="box">
      <div class="box-title">ویرایش فایل متنی: {_esc(target.name)}</div>
      <form method="POST" action="/retro/edit">
        <input type="hidden" name="share" value="{_esc(share_id)}">
        <input type="hidden" name="path" value="{_esc(rel_path)}">
        <textarea name="content" class="inp ltr" rows="20" style="width:98%;font-family:Consolas,monospace;" {("" if writable else "readonly")}>{_esc(text)}</textarea>
        <div style="margin-top:8px;">
          {save_btn}
          <a class="btn" href="/retro?share={q_share}&path={urllib.parse.quote(parent_rel)}">بازگشت</a>
        </div>
      </form>
    </div>
    """
    return _layout(target.name, body, user)


def render_rename(state: Any, user: Dict[str, Any], share_id: str, rel_path: str) -> bytes:
    _share, _root, target = state.resolve_path(share_id, rel_path)
    parent_rel = str(Path(rel_path).parent.as_posix())
    if parent_rel == ".":
        parent_rel = ""
    body = f"""
    <div class="box" style="max-width:460px;margin:20px auto;">
      <div class="box-title">تغییر نام: {_esc(target.name)}</div>
      <form method="POST" action="/retro/rename">
        <input type="hidden" name="share" value="{_esc(share_id)}">
        <input type="hidden" name="path" value="{_esc(rel_path)}">
        <input type="hidden" name="back" value="{_esc(parent_rel)}">
        <p>نام جدید:</p>
        <input type="text" name="new_name" class="inp" style="width:94%;" value="{_esc(target.name)}">
        <div style="margin-top:10px;">
          <input type="submit" value="ذخیره نام جدید" class="btn btn-primary">
          <a class="btn" href="/retro?share={urllib.parse.quote(share_id)}&path={urllib.parse.quote(parent_rel)}">انصراف</a>
        </div>
      </form>
    </div>
    """
    return _layout("تغییر نام", body, user)


def render_clipboard(state: Any, user: Dict[str, Any]) -> bytes:
    with state._lock:
        items = list(state.clipboard)
    items_html = ""
    for it in items:
        items_html += (
            f'<div class="box">'
            f'<div class="muted">کاربر: <strong>{_esc(it["user"])}</strong> | ساعت: {_esc(it["time"])}</div>'
            f'<pre style="white-space:pre-wrap;font-family:Tahoma,sans-serif;margin:8px 0;">{_esc(it["text"])}</pre>'
            f'</div>'
        )
    if not items_html:
        items_html = '<div class="box muted" align="center">هنوز متنی در کلیپ‌بورد شبکه ارسال نشده است.</div>'

    body = f"""
    <div class="box">
      <div class="box-title">کلیپ‌بورد اشتراکی شبکه محلی</div>
      <form method="POST" action="/retro/clipboard">
        <textarea name="text" class="inp" rows="4" style="width:98%;" placeholder="متن یا لینک را اینجا بنویسید..."></textarea>
        <div style="margin-top:8px;">
          <input type="submit" value="ارسال به کلیپ‌بورد شبکه" class="btn btn-primary">
        </div>
      </form>
    </div>
    {items_html}
    """
    return _layout("کلیپ‌بورد شبکه", body, user)


def save_multipart_uploads(
    rfile: Any,
    content_type: str,
    content_length: int,
    dest_dir: Path,
    root: Path,
) -> Tuple[int, int]:
    """Stream-parse multipart/form-data file uploads directly to disk without external libs.

    Returns (files_saved, total_bytes).
    """
    m = re.search(r'boundary=(?:"([^"]+)"|([^;\s]+))', content_type, re.IGNORECASE)
    if not m:
        raise ValueError("Invalid multipart boundary")
    boundary_str = m.group(1) or m.group(2)
    delim = b"--" + boundary_str.encode("latin-1")
    crlf_delim = b"\r\n" + delim

    remaining = content_length
    buf = b""

    def read_more(min_bytes: int = CHUNK_SIZE) -> bool:
        nonlocal remaining, buf
        if remaining <= 0:
            return False
        chunk = rfile.read(min(min_bytes, remaining))
        if not chunk:
            remaining = 0
            return False
        remaining -= len(chunk)
        buf += chunk
        return True

    # Locate initial boundary
    while delim not in buf:
        if not read_more():
            return 0, 0
    idx = buf.index(delim)
    buf = buf[idx + len(delim):]

    saved_files = 0
    total_bytes = 0

    while True:
        while len(buf) < 4 and read_more():
            pass
        if buf.startswith(b"--"):
            break
        if buf.startswith(b"\r\n"):
            buf = buf[2:]
        else:
            break

        # Read part headers
        while b"\r\n\r\n" not in buf:
            if not read_more():
                return saved_files, total_bytes
        hdr_end = buf.index(b"\r\n\r\n")
        raw_hdrs = buf[:hdr_end].decode("utf-8", errors="replace")
        buf = buf[hdr_end + 4:]

        # Extract filename from Content-Disposition
        fn_match = re.search(r'filename="([^"]*)"', raw_hdrs)
        filename = ""
        if fn_match:
            # IE on Windows 7 sometimes sends full path like C:\Users\...\file.txt
            raw_name = fn_match.group(1).replace("\\", "/").split("/")[-1]
            if raw_name.strip():
                filename = sanitize_filename(raw_name)

        out_file = None
        tmp_path = None
        dest_path = None
        if filename:
            dest_path = (dest_dir / filename).resolve()
            if not dest_path.is_relative_to(root):
                raise PermissionError("Upload path outside shared folder")
            tmp_path = dest_path.with_name(f".lanshare_retro_{secrets.token_hex(4)}.part")
            out_file = open(tmp_path, "wb")

        try:
            keep_tail = len(crlf_delim) + 2
            while True:
                pos = buf.find(crlf_delim)
                if pos != -1:
                    if out_file:
                        out_file.write(buf[:pos])
                        total_bytes += pos
                    buf = buf[pos + len(crlf_delim):]
                    break
                if len(buf) > keep_tail:
                    safe = len(buf) - keep_tail
                    if out_file:
                        out_file.write(buf[:safe])
                        total_bytes += safe
                    buf = buf[safe:]
                if not read_more():
                    if out_file and buf:
                        out_file.write(buf)
                        total_bytes += len(buf)
                    buf = b""
                    break
        finally:
            if out_file:
                out_file.close()
                if tmp_path and dest_path and tmp_path.exists():
                    os.replace(tmp_path, dest_path)
                    saved_files += 1

    return saved_files, total_bytes
