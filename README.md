<div align="center">

<img src="files/opt/arsinlocalshare/assets/ArsinLocalShare.png" alt="RT-AC68U CuRom" width="92" />

# 🚀 RT-AC68U_CuRom v4.0 — ArsinWRT Ultimate Edition
### 🌍 تنها رام کاستوم همه‌کاره جهان برای ASUS RT-AC68U با وای‌فای داخلی دو‌باند واقعی (`b43-next`) و کرنل مدرن Linux 6.18 + ایستگاه نصب ویندوز شبکه (PXE)
### 🌍 The World's Only All-in-One Custom OpenWrt Firmware for ASUS RT-AC68U with Native Dual-Band Wi-Fi (`b43-next`), Linux 6.18 Kernel & Gigabit Repair-Shop PXE Netboot Server

<p>
  <a href="../../releases/latest"><img src="https://img.shields.io/badge/Download-Latest%20v4.0.0--WiFi--PXE-0ea5e9?style=for-the-badge&logo=github" alt="Download Latest" /></a>
  <img src="https://img.shields.io/badge/Kernel-Linux%206.18.68-10b981?style=for-the-badge&logo=linux&logoColor=white" alt="Linux 6.18" />
  <img src="https://img.shields.io/badge/Wi--Fi-2.4GHz%20%2B%205GHz%20VHT80%20(866Mbps)-22c55e?style=for-the-badge&logo=wifi&logoColor=white" alt="Dual-Band Wi-Fi" />
  <img src="https://img.shields.io/badge/PXE%20Netboot-BIOS%20%2B%20UEFI%20%2B%20wimboot-f59e0b?style=for-the-badge" alt="PXE Netboot" />
  <img src="https://img.shields.io/badge/VPN-PassWall2%20%7C%20Xray%20%7C%20sing--box%20%7C%20WG-8b5cf6?style=for-the-badge" alt="VPN" />
  <img src="https://img.shields.io/badge/NAS-ArsinLocalShare%20%2B%20SMB3%20%2B%20FTP-ec4899?style=for-the-badge" alt="NAS" />
</p>

</div>

---

> 🏆 **چرا این پروژه در دنیا منحصربه‌فرد است؟**  
> سال‌ها کاربران **ASUS RT-AC68U** مجبور بودند بین **فریم‌ور قدیمی مارلین (کرنل ۲۰۰۹ Linux 2.6.36 با وای‌فای)** و **OpenWrt مدرن (بدون وای‌فای)** یکی را انتخاب کنند.  
> **`RT-AC68U_CuRom v4.0`** هر دو دنیا را یک‌جا دارد: **کرنل مدرن Linux 6.18.68 + درایور متن‌باز دو‌باند `kmod-b43-next` (2.4GHz + 5GHz VHT80 با سرعت لینک 866.7 Mbps)** به همراه یک **ایستگاه کامل نصب سیستم‌عامل شبکه (PXE) ویژه مراکز تعمیرات کامپیوتر و لپ‌تاپ**، **اینترنت آزاد کل شبکه (V2Ray/Xray/sing-box/WireGuard)**، **ابر خصوصی ArsinLocalShare** و **مرکز بازی آفلاین و شبیه‌ساز کنسول** — همه درون یک فایل `.trx` ایمن و آماده فلش!

---

## 🗺️ معماری سیستم (System Architecture)

```mermaid
flowchart TB
    WAN["🌐 Internet / Modem (WAN)"] --> RT["⚡ ASUS RT-AC68U CuRom v4.0<br/>Linux 6.18.68 • Dual-Core ARM • 128MB NAND • 256MB RAM + 128MB ZRAM"]
    SSD["💾 USB 3.0 SSD (/mnt/usb)<br/>Windows ISOs • WinPE • Linux ISOs • Software • Drivers • ROMs"] <--> RT

    RT --> WIFI["📡 Native Dual-Band Wi-Fi (kmod-b43-next)<br/>RT-AC68U-Arsin-2G (HT20) & RT-AC68U-Arsin-5G (VHT80 866Mbps)"]
    RT --> VPN["🛡️ Unfiltered Internet (PassWall2 FA)<br/>Xray + sing-box + WireGuard + OpenVPN • Iran Smart Split"]
    RT --> PXE["🖥️ ArsinPXE Gigabit Netboot (:8095)<br/>Legacy BIOS + UEFI 64/32 + wimboot → Auto Windows Setup"]
    RT --> SHOP["🧰 ArsinShop SMB3 NAS (ksmbd)<br/>\\192.168.1.1\Software • \Drivers • \Tools • \PXE"]
    RT --> CLOUD["📁 ArsinLocalShare (:8080)<br/>Private Cloud • Video Stream + SRT • Win7 Retro • PWA"]
    RT --> ARCADE["🎮 ArsinArcade (:8090)<br/>10 Offline HTML5 Games + NES/Sega/SNES/GBA/PS1 EmulatorJS"]

    PXE --> PC["💻 Customer PCs & Laptops (Gigabit LAN)<br/>Simultaneous Multi-PC OS Install + Post-Install Toolkit"]
    SHOP --> PC
```

---

## 🔥 امکانات کامل (6 ستون اصلی در یک روتر!)

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>📡 ۱. وای‌فای داخلی دو‌باند واقعی (Linux 6.18 + <code>b43-next</code>)</h3>
      <ul>
        <li>پشتیبانی بومی از هر دو رادیو <b>Broadcom BCM4360</b> با پچ SPROM Rev 11</li>
        <li>روشن خودکار در بوت اول: <code>RT-AC68U-Arsin-2G</code> (HT20) و <code>RT-AC68U-Arsin-5G</code> (<b>VHT80 — 866.7 Mbps</b>)</li>
        <li>رمز پیش‌فرض وای‌فای: <code>arsin1234</code> (قابل تغییر از LuCI)</li>
        <li>دستور عیب‌یابی سریع: <code>arsin-ctl wifi</code></li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>🖥️ ۲. ایستگاه بوت شبکه PXE تعمیراتی (<code>ArsinPXE :8095</code>)</h3>
      <ul>
        <li>پشتیبانی همزمان <b>Legacy BIOS</b> (<code>undionly.kpxe</code>)، <b>UEFI 64-bit</b> (<code>snponly.efi</code>) و <b>UEFI 32-bit</b> به‌صورت <b>۱۰۰٪ آفلاین داخل رام</b></li>
        <li><b>نصب خودکار ویندوز ۷/۱۰/۱۱ از روی SSD USB 3.0:</b> بوت فوق‌سریع HTTP گیگابیتی با <code>wimboot</code> + تزریق خودکار <code>ArsinInstall.bat</code> برای اتصال به SMB3 و اجرای مستقیم <code>setup.exe</code></li>
        <li>بوت WinPE (Sergei Strelec / Hiren's PE)، فایل‌های ISO لینوکس/تست + <b>netboot.xyz</b> آنلاین</li>
        <li><b>بسته Post-Install مغازه:</b> درایوهای شبکه <code>\Software</code>، <code>\Drivers</code>، <code>\Tools</code> + اسکریپت <code>ArsinShop_PostInstall.bat</code> با گزارش سلامت هارد، باتری لپ‌تاپ و درایورهای نصب‌نشده!</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🛡️ ۳. اینترنت بدون فیلتر کل شبکه (PassWall2 + Multi-VPN)</h3>
      <ul>
        <li><b>PassWall2 (26.12.1) با ترجمه فارسی</b> + هر دو هسته <b>Xray-core (26.11.9)</b> و <b>sing-box (1.14.0)</b></li>
        <li>قانون پیش‌فرض تفکیک هوشمند ایران (<code>IR</code> مستقیم، باقی ترافیک از VPN) + <code>flow_offloading=0</code> ضدنشتی TProxy</li>
        <li><b>WireGuard</b> بومی کرنل 6.18 + <b>OpenVPN (2.7.10)</b></li>
        <li>دیتابیس‌های به‌روز <code>v2ray-geoip</code>، <code>v2ray-geosite</code>، <code>geoview</code> و <code>chinadns-ng</code></li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>📁 ۴. ابر خصوصی ArsinLocalShare + سرویس‌های NAS</h3>
      <ul>
        <li><b>ArsinLocalShare v2.2</b> (پورت <code>8080</code>): اشتراک چندپوشه‌ای، حالت مهمان با TTL، استریم ویدئو + زیرنویس فارسی <code>.srt</code> + لینک VLC، آپلود چندگیگابایتی، نسخه رترو ویندوز ۷ و PWA موبایل</li>
        <li><b>ksmbd SMB3 (3.5.7)</b> در هسته کرنل (۳ برابر سریع‌تر و ۱۰ برابر کم‌مصرف‌تر از Samba4)</li>
        <li><b>FTP (<code>vsftpd</code>)</b> با UTF-8 فارسی + <b>SFTP (OpenSSH 10.6)</b></li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🎮 ۵. مرکز بازی و کنسول کلاسیک (<code>ArsinArcade :8090</code>)</h3>
      <ul>
        <li><b>۱۰ بازی آفلاین فوری HTML5</b> داخل خود رام: <code>Snake</code>، <code>Tetris</code>، <code>Space Invaders</code>، <code>2048</code>، <code>Pong (1P/2P)</code>، <code>Breakout</code>، <code>Flappy</code>، <code>Minesweeper</code>، <code>Tic-Tac-Toe AI</code>، <code>Memory Neon</code></li>
        <li><b>شبیه‌ساز کنسول (EmulatorJS WebAssembly):</b> میکرو (NES)، سگا (Genesis/MD)، SNES، گیم‌بوی (GB/GBA)، پلی‌استیشن ۱ (PS1 با تشخیص خودکار BIOS)، N64 و آتاری ۲۶۰۰</li>
        <li>اجرای Drag &amp; Drop + خواندن خودکار پوشه <code>/mnt/usb/roms/</code> + دانلود تک‌کلیک هسته‌های آفلاین روی SSD/USB</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>⚡ ۶. ArsinHub، ابزارهای حرفه‌ای و محافظت ضدبریک</h3>
      <ul>
        <li><b>ArsinHub (<code>:8888</code>):</b> داشبورد زنده CPU، RAM، ZRAM، NAND <code>/overlay</code>، USB، وای‌فای، PXE و VPN</li>
        <li><b>تم مدرن Argon</b> + <b>Aria2 / AriaNg (<code>/ariang</code>)</b> + <b>Web SSH (<code>ttyd :7681</code>)</b> + <b>AdBlock</b> + <b>SQM QoS (Cake)</b> + <b>Wake-on-LAN</b> + <b>nlbwmon</b> + <b>DDNS</b> + <b>UPnP</b></li>
        <li><b>محافظ ضدقفل <code>arsin-safeboot</code>:</b> محافظت OOM برای SSH/LuCI/DNS + <code>ZRAM 128MB</code> + عدم تماس با <code>boot/CFE</code> و <code>nvram</code></li>
      </ul>
    </td>
  </tr>
</table>

---

## 🔗 جدول دسترسی سریع سرویس‌ها و پوشه‌های شبکه مغازه

| سرویس / پوشه | آدرس IP / شبکه | دامنه محلی | اطلاعات ورود |
| :--- | :--- | :--- | :--- |
| **🖥️ ArsinPXE & Repair Shop** | `http://192.168.1.1:8095` (یا `/shop`) | `http://pxe.lan:8095` | بدون رمز |
| **⚡ ArsinHub (داشبورد اصلی)** | `http://192.168.1.1:8888` (یا `/hub`) | `http://arsin.lan:8888` | بدون رمز |
| **📁 ArsinLocalShare (ابر فایل)** | `http://192.168.1.1:8080` (یا `/share`) | `http://share.lan:8080` | `admin` / `admin123` |
| **🎮 ArsinArcade (مرکز بازی)** | `http://192.168.1.1:8090` (یا `/play`) | `http://arcade.lan:8090` | بدون رمز |
| **⚙️ OpenWrt LuCI + PassWall2** | `http://192.168.1.1` | `http://router.lan` | `root` (بدون رمز در بوت اول) |
| **⬇️ AriaNg (دانلود منیجر)** | `http://192.168.1.1/ariang` | `http://dl.lan/ariang` | بدون رمز |
| **💻 Web Terminal (`ttyd`)** | `http://192.168.1.1:7681` | `http://router.lan:7681` | `root` |
| **🧰 پوشه نرم‌افزار و درایور مغازه** | `\\192.168.1.1\Software` • `\Drivers` • `\Tools` | `\\RT-AC68U-Arsin\Software` | Guest (SMB3 پرسرعت) |
| **💿 پوشه ایمیج‌های بوت PXE** | `\\192.168.1.1\PXE` | `\\RT-AC68U-Arsin\PXE` | Guest (SMB3 پرسرعت) |
| **📡 وای‌فای دو‌باند (2.4G / 5G)** | `RT-AC68U-Arsin-2G` / `RT-AC68U-Arsin-5G` | — | `arsin1234` |

---

## 📦 دانلود نسخه‌های آماده (`.trx`) از بخش [Releases](../../releases)

| نسخه | کرنل و وای‌فای | حجم | کاربرد پیشنهادی |
| :--- | :--- | :---: | :--- |
| 🌟 **`v4.0.0-wifi-pxe` (`full.trx`)** *(توصیه‌شده)* | **Linux 6.18.68 + وای‌فای دو‌باند `b43-next` + ایستگاه PXE تعمیراتی** | **~58 MB** | نسخه نهایی همه‌کاره با وای‌فای واقعی، PXE گیگابیتی، PassWall2 فارسی، ArsinLocalShare و ArsinArcade |
| **`v2.0.0` (`bootstrap-cfe.trx`)** | OpenWrt 24.10.8 LTS (سبک مخصوص CFE) | **10.5 MB** | فلش مرحله اول از فریم‌ور کارخانه‌ای ASUS یا Asuswrt-Merlin از طریق حالت `CFE miniWeb Server` |

📖 **راهنماهای کامل فارسی:**
* 📘 [راهنمای کامل نصب و فلش ایمن (از Merlin / ASUS و از OpenWrt)](docs/FLASHING_GUIDE_FA.md)
* 🖥️ [راهنمای تخصصی راه‌اندازی ایستگاه نصب ویندوز PXE و شبکه تعمیرات مغازه](docs/PXE_REPAIR_SHOP_GUIDE_FA.md)

---

## 🛠️ ساخت مجدد از سورس (Reproducible Build)
```bash
git clone https://github.com/ArsinShaabani/RT-AC68U_CuRom.git
cd RT-AC68U_CuRom
chmod +x scripts/check_overlay.sh scripts/build-wifi.sh
./scripts/check_overlay.sh
./scripts/build-wifi.sh   # ساخت نسخه کامل v4.0.0-WiFi-PXE (Linux 6.18 + b43-next)
```
