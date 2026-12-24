<div align="center">
  <h1>🚀 RT-AC68U_CuRom (ArsinWRT Edition)</h1>
  <p><strong>رام کاستوم همه‌کاره مبتنی بر OpenWrt 24.10.8 برای روتر ASUS RT-AC68U</strong></p>
  <p><em>Custom All-in-One OpenWrt 24.10.8 Firmware for ASUS RT-AC68U — Multi-Protocol VPN (V2Ray/Xray/sing-box/WireGuard/OpenVPN), Offline HTML5 &amp; Retro Console Arcade, ArsinLocalShare Private Cloud, NAS (SMB/FTP/DLNA/SFTP), Aria2 &amp; Power Tools</em></p>

  <p>
    <img src="https://img.shields.io/badge/Router-ASUS%20RT--AC68U-0ea5e9?style=for-the-badge" alt="ASUS RT-AC68U" />
    <img src="https://img.shields.io/badge/OpenWrt-24.10.8%20(bcm53xx)-22c55e?style=for-the-badge" alt="OpenWrt 24.10.8" />
    <img src="https://img.shields.io/badge/VPN-PassWall2%20%7C%20Xray%20%7C%20sing--box%20%7C%20WG-8b5cf6?style=for-the-badge" alt="VPN" />
    <img src="https://img.shields.io/badge/Arcade-HTML5%20%2B%20EmulatorJS-f59e0b?style=for-the-badge" alt="Arcade" />
    <img src="https://img.shields.io/badge/Cloud-ArsinLocalShare%20%2B%20SMB%2FFTP%2FDLNA-ec4899?style=for-the-badge" alt="Cloud" />
  </p>
</div>

---

## ✨ امکانات کلیدی رام (Features)

### 🛡️ ۱. اینترنت بدون فیلتر و مجموعه کامل VPN در سطح روتر
* **PassWall2 با ترجمه رسمی فارسی (`luci-i18n-passwall2-fa`)**: پشتیبانی کامل از **VLESS، VMess، Reality، Trojan، Shadowsocks، Hysteria2، TUIC** با هر دو هسته قدرتمند **Xray-core** و **sing-box** + دیتابیس‌های به‌روز `v2ray-geoip` و `v2ray-geosite` + `chinadns-ng` + `geoview`.
* **قانون پیش‌فرض تفکیک هوشمند ایران (`IranDirect`)**: سایت‌های `.ir` و آی‌پی‌های ایران/شبکه محلی مستقیم باز می‌شوند و باقی ترافیک از VPN عبور می‌کند.
* **WireGuard** (هسته کرنل پرسرعت) و **OpenVPN** (پشتیبانی کامل فایل‌های `.ovpn` از داخل پنل وب).

### 🎮 ۲. ArsinArcade — پورتال بازی تحت وب و شبیه‌ساز کنسول کلاسیک (`:8090`)
* **۸ بازی آفلاین فوری HTML5** (ساخته‌شده داخل خود رام بدون نیاز به اینترنت یا فلش USB):
  `Neon Snake` • `Cyber Tetris` • `Star Defender` • `2048 Neon` • `Turbo Pong (1P/2P)` • `Arkanoid Neon` • `Cyber Bird` • `Minesweeper`
* **شبیه‌ساز کنسول‌های کلاسیک در مرورگر (EmulatorJS WebAssembly)**:
  پشتیبانی از **NES (میکرو)، Sega Genesis/MD (سگا)، SNES، Game Boy / GBA، PlayStation 1 (PS1)، N64 و Atari 2600**.
* اجرای مستقیم رام با **Drag & Drop** از گوشی/کامپیوتر **یا** خواندن خودکار آرشیو رام‌ها از فلش USB (`/mnt/usb/roms/<system>/`) با پشتیبانی دسته بلوتوث/USB، دکمه لمسی موبایل، Save/Load و **دکمه تک‌کلیک دانلود هسته‌های آفلاین روی USB**.

### 📁 ۳. ArsinLocalShare (نسخه روتر) + سرویس‌های کامل اشتراک شبکه محلی
* **ArsinLocalShare v2.2** با **تمام امکانات نسخه دسکتاپ** به‌صورت بومی روی پورت `8080`:
  * رابط کاربری مدرن فارسی/انگلیسی (تاریک/روشن) + **نصب PWA روی گوشی**
  * **نسخه رترو (`/retro/login`)** سازگار با ویندوز ۷ و مرورگرهای قدیمی
  * **حالت مهمان (Guest Mode)** با پوشه مجزا و پاک‌سازی خودکار فایل‌های موقت (TTL)
  * **استریم ویدئو HTTP 206 Range** + تبدیل خودکار زیرنویس فارسی `.srt` به WebVTT + ساخت لینک مستقیم **VLC / MX Player / PotPlayer**
  * آپلود استریمی چندگیگابایتی با مصرف رم ناچیز، لینک اشتراک موقت با PIN و انقضا، سطل زباله و بازیابی، استخراج ZIP، هش MD5/SHA-256، چت و کلیپ‌بورد شبکه، کد QR و مانیتور دستگاه‌های متصل.
* **Samba 4 (`SMB2/SMB3`)**: دسترسی مستقیم از ویندوز (`\\192.168.1.1\USB`)، اندروید و macOS.
* **FTP (`vsftpd`)**: سرور سریع FTP محلی (`ftp://192.168.1.1`) با پشتیبانی کامل UTF-8 و نام فایل فارسی.
* **MiniDLNA**: پخش فیلم و موسیقی روی تلویزیون هوشمند (Smart TV)، پلی‌استیشن و ایکس‌باکس.
* **SFTP (`openssh-sftp-server`)**: انتقال امن فایل با WinSCP / FileZilla / RaiDrive.

### ⚡ ۴. امکانات اضافه اختصاصی (`ArsinHub` و ابزارهای حرفه‌ای)
* **ArsinHub (`:8888`)**: داشبورد یکپارچه و زنده روتر (نمایش لحظه‌ای CPU، RAM، ZRAM، فضای USB، دستگاه‌های متصل و وضعیت همه سرویس‌ها).
* **تم مدرن Argon** به‌عنوان پوسته پیش‌فرض LuCI + منوی میانبر `Services → ArsinHub & Apps`.
* **Aria2 + AriaNg (`/ariang`)**: دانلود منیجر شبانه لینک مستقیم و تورنت مستقیم روی فلش USB روتر.
* **Web Terminal (`ttyd` روی `:7681`)**: ترمینال SSH کامل داخل مرورگر + ابزار خط فرمان اختصاصی **`arsin-ctl`**.
* **AdBlock**: مسدودسازی تبلیغات و ردیاب‌ها در سطح کل شبکه خانه.
* **SQM QoS (Cake)**: کاهش پینگ و حذف Bufferbloat برای گیمینگ آنلاین.
* **Wake-on-LAN (`luci-app-wol`)** + **مانیتور مصرف اینترنت هر دستگاه (`nlbwmon`)** + **UPnP** + **DDNS**.
* **Plug-and-Play USB 3.0 / 2.0 Automount**: اتصال خودکار فلش و هارد با فرمت‌های `NTFS (ntfs3)`، `exFAT`، `ext4` و `FAT32` به `/mnt/usb` و ساخت خودکار پوشه‌های اشتراک و رام بازی.
* **ZRAM Compressed Swap (128 MB)** به‌طور پیش‌فرض فعال برای جلوگیری از کمبود رم (256 MB) هنگام اجرای همزمان Xray و سرویس‌ها + دستور `arsin-ctl create-swap 512` برای ساخت Swap روی USB.
* **درایورهای USB Wi-Fi و USB 4G/5G Tethering**: پشتیبانی از دانگل‌های وای‌فای USB (`mt7601u`, `mt76x2u`, `rt2800-usb`, `ath9k-htc`, `rtl8xxxu`) و اینترنت USB گوشی/مودم 4G (`RNDIS`, `CDC-Ether`, `QMI`).

> ⚠️ **نکته مهم سخت‌افزاری ASUS RT-AC68U در OpenWrt:**  
> به دلیل بسته بودن درایور تراشه وای‌فای Broadcom BCM4360 در OpenWrt رسمی، وای‌فای داخلی 5GHz روی این مدل در OpenWrt پشتیبانی نمی‌شود. برای وای‌فای می‌توانید از یک اکسس‌پوینت متصل به پورت LAN یا یک **دانگل وای‌فای USB سازگار** (که درایورهای آن داخل همین رام نصب شده) استفاده کنید.

---

## 🔗 جدول پورت‌ها و آدرس‌های دسترسی سریع

| سرویس | آدرس IP | دامنه محلی (`.lan`) | اطلاعات ورود پیش‌فرض |
| :--- | :--- | :--- | :--- |
| **ArsinHub (داشبورد یکپارچه)** | `http://192.168.1.1:8888` (یا `/hub`) | `http://arsin.lan:8888` | بدون رمز |
| **ArsinLocalShare (ابر فایل)** | `http://192.168.1.1:8080` (یا `/share`) | `http://share.lan:8080` | `admin` / `admin123` (و حالت مهمان) |
| **ArsinArcade (مرکز بازی)** | `http://192.168.1.1:8090` (یا `/play`) | `http://arcade.lan:8090` | بدون رمز |
| **پنل OpenWrt (LuCI + PassWall2)** | `http://192.168.1.1` | `http://router.lan` | `root` (بدون رمز در بوت اول) |
| **AriaNg (دانلود منیجر)** | `http://192.168.1.1/ariang` | `http://dl.lan/ariang` | بدون رمز |
| **Web Terminal (ttyd)** | `http://192.168.1.1:7681` | `http://router.lan:7681` | `root` |
| **Samba4 (SMB)** | `\\192.168.1.1\USB` | `\\RT-AC68U-Arsin\USB` | Guest (قابل تغییر در LuCI) |
| **FTP (vsftpd)** | `ftp://192.168.1.1:21` | `ftp://share.lan` | Anonymous / `root` |

---

## 📥 دانلود فایل آماده رام (`.trx`)
فایل‌های آماده فلش برای هر دو نسخه **Full** و **Lite** به‌صورت خودکار توسط GitHub Actions ساخته شده و در بخش **[Releases](../../releases)** قرار دارند:
1. **`RT-AC68U_CuRom-...-full.trx`**: نسخه کامل شامل **Xray-core + sing-box** و تمام امکانات (مناسب ارتقا از OpenWrt).
2. **`RT-AC68U_CuRom-...-lite32m.trx`**: نسخه سبک‌تر با **Xray-core** (بدون باینری sing-box) برای فلش راحت‌تر از CFE/Recovery.

📖 **راهنمای گام‌به‌گام نصب، تنظیم V2Ray/PassWall2 و اضافه کردن بازی‌های کنسولی را در [docs/FLASHING_GUIDE_FA.md](docs/FLASHING_GUIDE_FA.md) بخوانید.**

---

## 🛠️ ساخت دستی رام روی لینوکس (Local Build)
```bash
git clone https://github.com/ArsinShaabani/RT-AC68U_CuRom.git
cd RT-AC68U_CuRom
chmod +x scripts/build.sh scripts/check_overlay.sh
./scripts/check_overlay.sh
./scripts/build.sh all   # خروجی‌ها در پوشه dist/
```
