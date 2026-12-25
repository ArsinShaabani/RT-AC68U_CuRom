<div align="center">
  <h1>🚀 RT-AC68U_CuRom v3.0.0 — Wi-Fi Edition (ArsinWRT)</h1>
  <p><strong>رام کاستوم همه‌کاره با وای‌فای دو‌باند واقعی 2.4GHz + 5GHz (VHT80) مبتنی بر OpenWrt Linux 6.18 + <code>kmod-b43-next</code> برای روتر ASUS RT-AC68U</strong></p>
  <p><em>Dual-Band BCM4360 Wi-Fi (b43-next) + PassWall2 (Xray/sing-box) + WireGuard/OpenVPN + 10 Offline HTML5 Games &amp; Retro Console Emulators + ArsinLocalShare v2.2 + ksmbd SMB3 / FTP / SFTP + Aria2 &amp; SafeBoot OOM Guard</em></p>

  <p>
    <img src="https://img.shields.io/badge/Router-ASUS%20RT--AC68U-0ea5e9?style=for-the-badge" alt="ASUS RT-AC68U" />
    <img src="https://img.shields.io/badge/Wi--Fi-2.4GHz%20%2B%205GHz%20VHT80%20(b43--next)-22c55e?style=for-the-badge" alt="Dual-Band Wi-Fi" />
    <img src="https://img.shields.io/badge/Kernel-Linux%206.18%20%7C%2024.10.8%20LTS-10b981?style=for-the-badge" alt="Kernel" />
    <img src="https://img.shields.io/badge/VPN-PassWall2%20%7C%20Xray%20%7C%20sing--box%20%7C%20WG-8b5cf6?style=for-the-badge" alt="VPN" />
    <img src="https://img.shields.io/badge/Arcade-10%20HTML5%20%2B%20EmulatorJS-f59e0b?style=for-the-badge" alt="Arcade" />
  </p>
</div>

> 🎉 **جدید در نسخه `v3.0.0-wifi`:** وای‌فای داخلی دو‌باند **ASUS RT-AC68U (BCM4360)** با درایور متن‌باز **`kmod-b43-next`** روی کرنل مدرن **Linux 6.18** کاملاً فعال است! در بوت اول هر دو شبکه **`RT-AC68U-Arsin-2G`** و **`RT-AC68U-Arsin-5G` (VHT80 — 866.7 Mbps)** با رمز پیش‌فرض `arsin1234` به‌صورت خودکار روشن می‌شوند. دانلود از [Release v3.0.0-wifi](../../releases/tag/v3.0.0-wifi).

---

## 🛡️ چرا هیچ خطری برای هارد بریک شدن ASUS RT-AC68U وجود ندارد؟
* **عدم دستکاری بوت‌لودر و NVRAM:** فایل `.trx` ساخته شده توسط OpenWrt `bcm53xx` تنها روی پارتیشن **`firmware` (`0x00200000–0x08000000`، ۱۲۶ مگابایت)** نوشته می‌شود و هیچ‌گونه دسترسی یا نوشتنی روی پارتیشن‌های **`boot` (CFE)** و **`nvram`** ندارد. حالت بازیابی **CFE Rescue Mode** (نگه‌داشتن Reset هنگام روشن کردن) همیشه سالم و در دسترس می‌ماند.
* **نسخه اختصاصی `bootstrap-cfe.trx` (زیر ۱۸ مگابایت):** برای مهاجرت ۱۰۰٪ ایمن از فریم‌ور کارخانه‌ای ASUS / حالت CFE Recovery بدون برخورد به محدودیت حجم ۳۲ مگابایتی CFE، سپس ارتقای راحت با یک کلیک به نسخه `full.trx` یا `lite.trx` از داخل OpenWrt.
* **مکانیزم ضدقفل و محافظت رم (`arsin-safeboot` + `99-arsin-memory.conf`):** پردازش‌های حیاتی (`dropbear`، `uhttpd`، `dnsmasq`) در برابر OOM Killer محافظت می‌شوند (`oom_score_adj=-500`)، پورت‌های LAN (`192.168.1.1`) و LuCI روی پورت ۸۰ هرگز دستکاری نمی‌شوند، و ۱۲۸ مگابایت ZRAM فشرده به همراه تنظیمات بهینه `Aria2` و `AdBlock` (خاموش در بوت اول) از پر شدن رم ۲۵۶ مگابایتی جلوگیری می‌کند.
* **گیت‌های اعتبارسنجی خودکار (`check_overlay.sh` و `verify_trx_safety`):** بررسی خودکار هدر `HDR0`، شناسه سخت‌افزاری `RT-AC68U`، سقف حجم مجاز پارتیشن، نبودن دستورات خطرناک `mtd`/`nvram`، و صحت کامل اسکریپت‌ها قبل از انتشار هر نسخه.

---

## ✨ امکانات کلیدی نسخه v2.0.0

### 🛡️ ۱. اینترنت بدون فیلتر و VPN چندپروتکلی (اصلاح‌شده و بدون نشتی)
* **PassWall2 (`26.12.1`) با ترجمه فارسی (`luci-i18n-passwall2-fa`)** + هر دو هسته **Xray-core (`26.11.9`)** و **sing-box (`1.14.6`)** + `v2ray-geoip` / `v2ray-geosite` / `geoview` / `chinadns-ng`.
* **اجرای دقیق تنظیمات ایران (`zz-91-arsin-network-vpn`):** اجرای تضمینی پس از ساخت کانفیگ PassWall2، تنظیم گروه Shunt روی **`IR` (سایت‌های `.ir` و ایران مستقیم، باقی ترافیک از VPN)**، و **غیرفعال‌سازی `flow_offloading=0`** برای جلوگیری از دور خوردن TProxy در `nftables`.
* **WireGuard** (کرنل) و **OpenVPN** (`.ovpn`).

### 🎮 ۲. ArsinArcade v2.0 — پورتال بازی تحت وب و شبیه‌ساز کنسول (`:8090`)
* **۱۰ بازی آفلاین فوری HTML5** داخل خود رام (بدون نیاز به اینترنت یا USB):
  `Neon Snake` • `Cyber Tetris` • `Star Defender` • `2048 Neon` • `Turbo Pong (1P/2P)` • `Arkanoid Neon` • `Cyber Bird` • `Minesweeper` • `Tic-Tac-Toe AI` • `Memory Neon`
* **شبیه‌ساز کنسول کلاسیک (EmulatorJS WebAssembly)** برای **میکرو (NES)، سگا (Genesis/MD)، SNES، گیم‌بوی (GB/GBA)، پلی‌استیشن ۱ (PS1 با تشخیص خودکار BIOS)، N64 و آتاری ۲۶۰۰**.
* پشتیبانی ایمن از نام فایل‌های فارسی/فاصله‌دار/خاص (`encodeURIComponent`)، اجرای مستقیم با Drag & Drop، خواندن خودکار پوشه `/mnt/usb/roms/` و **دانلود تک‌کلیک هسته‌های آفلاین روی USB**.

### 📁 ۳. ArsinLocalShare v2.2 (نسخه روتر) + سرویس‌های کامل NAS محلی
* **ArsinLocalShare (`:8080`)** با تمام امکانات نسخه دسکتاپ: داشبورد مدرن فارسی/تاریک + PWA موبایل، نسخه رترو ویندوز ۷ (`/retro/login`)، حالت مهمان با TTL، استریم ویدئو HTTP 206 + زیرنویس فارسی `.srt` + لینک VLC، آپلود چندگیگابایتی، سطل زباله، ZIP، کلیپ‌بورد شبکه و QR.
* **Samba 4 (`SMB2/SMB3`)**: `\\192.168.1.1\USB` و `\\192.168.1.1\RouterShare`.
* **FTP (`vsftpd 3.0.5`)**: `ftp://192.168.1.1` (با رفع کامل باگ‌های `ftpd_banner`، `allow_writeable_chroot=YES` و `check_shell=NO`).
* **MiniDLNA** (پخش فیلم روی Smart TV / کنسول‌ها) + **SFTP (`openssh-sftp-server`)**.

### ⚡ ۴. امکانات اضافه اختصاصی
* **ArsinHub v2.0 (`:8888`)**: داشبورد زنده روتر با نمایش CPU، RAM، ZRAM، **فضای آزاد NAND (`/overlay`)**، فضای USB، دستگاه‌های متصل و وضعیت همه سرویس‌ها.
* **تم مدرن Argon** + **Aria2 / AriaNg (`/ariang`)** (بهینه‌شده برای رم ۲۵۶ مگابایت) + **Web Terminal (`ttyd` روی `:7681`)** + **AdBlock** + **SQM QoS (Cake)** + **Wake-on-LAN** + **nlbwmon** + **UPnP** + **DDNS**.
* **اتصال خودکار USB 3.0/2.0 (بدون تداخل با `block-mount`)**: پشتیبانی `NTFS (ntfs3)`، `exFAT`، `ext4`، `FAT32` + اسکن خودکار در بوت + ابزار خط فرمان **`arsin-ctl`** (`status`، `health`، `create-swap`، `sync-cores`، `restart`).
* **درایورهای USB Wi-Fi و USB 4G/5G Tethering** (`mt7601u`, `mt76x2u`, `rt2800-usb`, `ath9k-htc`, `rtl8xxxu`, `RNDIS`, `CDC-Ether`, `QMI`).

> ⚠️ **یادآوری وای‌فای داخلی RT-AC68U:** در OpenWrt رسمی، درایور وای‌فای داخلی 5GHz تراشه Broadcom BCM4360 بسته است؛ می‌توانید از اکسس‌پوینت LAN یا دانگل وای‌فای USB (که درایورهایش داخل این رام آماده است) استفاده کنید.

---

## 📦 جدول نسخه‌های آماده دانلود در [Releases](../../releases)

| فایل | حجم | کاربرد پیشنهادی |
| :--- | :---: | :--- |
| **`RT-AC68U_CuRom-v2.0.0-OpenWrt-24.10.8-bootstrap-cfe.trx`** | **~13 MB** | فلش اول ۱۰۰٪ ایمن از فریم‌ور کارخانه‌ای ASUS / حالت CFE Recovery یا بازیابی اضطراری |
| **`RT-AC68U_CuRom-v2.0.0-OpenWrt-24.10.8-full.trx`** *(پیشنهادی)* | **~57 MB** | نسخه کامل (**Xray + sing-box + تمام سرویس‌ها**) برای ارتقا از OpenWrt (`sysupgrade`) — ~65 MB فضای آزاد NAND |
| **`RT-AC68U_CuRom-v2.0.0-OpenWrt-24.10.8-lite.trx`** | **~43 MB** | نسخه سبک‌تر (**Xray + تمام سرویس‌ها** بدون sing-box) — ~79 MB فضای آزاد NAND |

📖 **راهنمای گام‌به‌گام فارسی نصب و بازیابی CFE را در [docs/FLASHING_GUIDE_FA.md](docs/FLASHING_GUIDE_FA.md) بخوانید.**
