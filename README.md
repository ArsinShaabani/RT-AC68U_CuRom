<div align="center">

<img src="files/opt/arsinlocalshare/assets/ArsinLocalShare.png" alt="RT-AC68U CuRom" width="92" />

# 🚀 RT-AC68U_CuRom v4.5 Pro — ArsinWRT Ultimate Shop & Home Edition
### 🌍 تنها رام کاستوم همه‌کاره جهان برای ASUS RT-AC68U با وای‌فای داخلی دو‌باند واقعی (`b43-next`)، کرنل مدرن Linux 6.18، ایستگاه بوت شبکه ویندوز ۱۰/۱۱ و اوبونتو (PXE + Samba 4 + NFS) و تم‌های AETHERIA
### 🌍 The World's Only All-in-One Custom OpenWrt Firmware for ASUS RT-AC68U with Native Dual-Band Wi-Fi (`b43-next`), Linux 6.18 Kernel, Production Windows 10/11 & Ubuntu Zero-RAM PXE Netboot Server, Samba 4 SMB3, NFSv3/v4 & Auto SSD Config Backup

<p>
  <a href="../../releases/latest"><img src="https://img.shields.io/badge/Download-Latest%20v4.5.0--WiFi--PXE--Pro-0ea5e9?style=for-the-badge&logo=github" alt="Download Latest" /></a>
  <img src="https://img.shields.io/badge/Kernel-Linux%206.18.68-10b981?style=for-the-badge&logo=linux&logoColor=white" alt="Linux 6.18" />
  <img src="https://img.shields.io/badge/Wi--Fi-2.4GHz%20%2B%205GHz%20VHT80%20(866Mbps)-22c55e?style=for-the-badge&logo=wifi&logoColor=white" alt="Dual-Band Wi-Fi" />
  <img src="https://img.shields.io/badge/PXE%20Netboot-Win10%2F11%20ISO%20%2B%20Ubuntu%20NFS-f59e0b?style=for-the-badge" alt="PXE Netboot" />
  <img src="https://img.shields.io/badge/VPN-PassWall2%20%7C%20Xray%20%7C%20sing--box%20%7C%20WG-8b5cf6?style=for-the-badge" alt="VPN" />
  <img src="https://img.shields.io/badge/USB%20Wizard-ArsinUSB__Creator%20v4.5-ec4899?style=for-the-badge" alt="ArsinUSB Creator" />
</p>

</div>

---

> 🏆 **چرا این پروژه در دنیا منحصربه‌فرد است؟**  
> سال‌ها کاربران **ASUS RT-AC68U** مجبور بودند بین **فریم‌ور قدیمی مارلین (کرنل ۲۰۰۹ Linux 2.6.36 با وای‌فای)** و **OpenWrt مدرن (بدون وای‌فای)** یکی را انتخاب کنند.  
> **`RT-AC68U_CuRom v4.5 Pro`** هر دو دنیا را یک‌جا دارد: **کرنل مدرن Linux 6.18.68 + درایور متن‌باز دو‌باند `kmod-b43-next` (2.4GHz + 5GHz VHT80 با سرعت لینک 866.7 Mbps)** به همراه یک **ایستگاه کامل و تست‌شده نصب شبکه ویندوز ۱۰/۱۱ و اوبونتو (PXE + Samba 4 + NFS Zero-RAM)** ویژه مراکز تعمیرات کامپیوتر و لپ‌تاپ، **اینترنت آزاد کل شبکه (V2Ray/Xray/sing-box/WireGuard)**، **ابر خصوصی ArsinLocalShare**، **مرکز بازی ۱۰۰٪ آفلاین کنسول کلاسیک (شامل PS1 با OpenBIOS)** و **ابزار تک‌کلیک ساخت فلش `ArsinUSB_Creator`** — همه با تم‌های مدرن **AETHERIA** و رنج IP بدون تداخل مغازه (`192.168.50.1`)!

---

## 🗺️ معماری سیستم (System Architecture)

```mermaid
flowchart TB
    WAN["🌐 Internet / Shop Modem (WAN DHCP)<br/>192.168.1.x / 2.x / 8.x / 10.x — Zero Conflict!"] --> RT["⚡ ASUS RT-AC68U CuRom v4.5 Pro (192.168.50.1)<br/>Linux 6.18.68 • Dual-Core ARM • 128MB NAND • 256MB RAM + 128MB ZRAM"]
    SSD["💾 USB 3.0 SSD (/mnt/usb)<br/>Windows ISOs • WinPE • Ubuntu/Linux ISOs • Software • Drivers • ROMs • Backups"] <--> RT

    RT --> WIFI["📡 Native Dual-Band Wi-Fi (kmod-b43-next)<br/>ArsinNetwork (2.4G) & ArsinNetwork_5G (VHT80 866Mbps)"]
    RT --> VPN["🛡️ Unfiltered Internet (PassWall2 FA)<br/>Xray + sing-box + WireGuard + OpenVPN • Iran Smart Split"]
    RT --> PXE["🖥️ ArsinPXE Gigabit Netboot (:8095)<br/>Legacy BIOS + UEFI64/32 + Loop-Mount ISOs + Samba4 Win10/11 + NFS Ubuntu"]
    RT --> SHOP["🧰 ArsinShop SMB3 NAS (Samba 4.24)<br/>\\192.168.50.1\Software • \Drivers • \Tools • \PXE • \PXE-ISO"]
    RT --> CLOUD["📁 ArsinLocalShare (:8080)<br/>Private Cloud • Hidden Folders • Video Stream + SRT • Win7 Retro • PWA"]
    RT --> ARCADE["🎮 ArsinArcade (:8090)<br/>100% Offline EmulatorJS (PS1/NES/Sega/SNES/GBA/N64) + 10 HTML5 Games"]

    PXE --> PC["💻 Customer PCs & Laptops (Gigabit LAN)<br/>Simultaneous Multi-PC OS Install + Post-Install Toolkit"]
    SHOP --> PC
```

---

## 🔥 امکانات کامل نسخه v4.5 Pro (7 ستون اصلی در یک روتر!)

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>📡 ۱. وای‌فای داخلی دو‌باند واقعی (Linux 6.18 + <code>b43-next</code>)</h3>
      <ul>
        <li>پشتیبانی بومی از هر دو رادیو <b>Broadcom BCM4360</b> با پچ SPROM Rev 11</li>
        <li>روشن خودکار در بوت اول: <code>ArsinNetwork</code> (2.4GHz ch 6) و <code>ArsinNetwork_5G</code> (<b>5GHz ch 36 VHT80 — 866.7 Mbps</b>)</li>
        <li>رمز پیش‌فرض وای‌فای: <code>AghaVali</code> (قابل تغییر از LuCI)</li>
        <li>روشن شدن خودکار چراغ آبی USB 3.0 با تریگر <code>usbport</code></li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>🖥️ ۲. ایستگاه بوت شبکه PXE تعمیراتی (<code>ArsinPXE :8095</code>)</h3>
      <ul>
        <li><b>تست‌شده روی سخت‌افزار واقعی:</b> بوت فوری UEFI 64/32 و Legacy BIOS با منوی گرافیکی رنگی AETHERIA (1024×768)</li>
        <li><b>Zero-Extract ISO + پوشه:</b> مانت خودکار فایل‌های <code>.iso</code> ویندوز ۱۰/۱۱، WinPE و لینوکس بدون نیاز به اکسترکت</li>
        <li><b>Samba 4.24 SMB3 + ضد ارور 53:</b> جایگزین <code>ksmbd</code> (بدون باگ قفل ۳۲ بیتی کرنل)، همراه با TCP Keepalive سریع (۱۹ ثانیه) و پاک‌سازی آنی سشن‌های مرده در ریست سیستم مشتری!</li>
        <li><b>سرور کرنل NFS (<code>nfs-kernel-server</code>):</b> بوت مستقیم <b>Ubuntu 6.6GB</b> بدون پر شدن رم (حتی روی سیستم‌های ۲ تا ۴ گیگ رم!)</li>
        <li><b>بسته Post-Install مغازه:</b> درایوهای <code>\Software</code>، <code>\Drivers</code>، <code>\Tools</code> + اسکریپت <code>ArsinShop_PostInstall.bat</code></li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🛡️ ۳. اینترنت بدون فیلتر کل شبکه (PassWall2 + Multi-VPN)</h3>
      <ul>
        <li><b>PassWall2 با ترجمه فارسی</b> + هر دو هسته <b>Xray-core</b> و <b>sing-box</b></li>
        <li>تفکیک هوشمند ایران (<code>IR</code> مستقیم، باقی ترافیک از VPN) + <code>flow_offloading=0</code> ضدنشتی TProxy</li>
        <li><b>WireGuard</b> بومی کرنل 6.18 + <b>OpenVPN</b></li>
        <li>دریافت خودکار اینترنت از پورت آبی WAN (DHCP) بدون هیچ تداخلی با مودم مغازه (<code>192.168.50.1</code>)</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>📁 ۴. ابر خصوصی ArsinLocalShare + سرویس‌های NAS</h3>
      <ul>
        <li><b>ArsinLocalShare v2.2</b> (پورت <code>8080</code>): اشتراک چندپوشه‌ای، <b>مخفی‌سازی پوشه‌های دلخواه از پنل ادمین</b>، حالت مهمان با TTL، استریم ویدئو + زیرنویس فارسی <code>.srt</code> + لینک VLC، نسخه رترو ویندوز ۷ و PWA موبایل</li>
        <li><b>Samba 4 SMB3</b> (کاربر <code>arsin</code> / <code>arsin123</code> + Guest) سازگار کامل با ویندوز ۱۰/۱۱ 24H2/26H2</li>
        <li><b>FTP امن LAN-only (<code>vsftpd</code>)</b> + <b>SFTP</b> + <b>MiniDLNA</b></li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🎮 ۵. مرکز بازی ۱۰۰٪ آفلاین و PS1 (<code>ArsinArcade :8090</code>)</h3>
      <ul>
        <li><b>شبیه‌ساز کنسول کلاسیک کاملاً آفلاین (EmulatorJS v4.2.3 + ۱۸ هسته WASM):</b> پلی‌استیشن ۱ (PS1 با <b>OpenBIOS</b> آزاد + تبدیل <code>.chd</code>)، میکرو (NES)، سگا (Genesis/GG)، SNES، GBA/GB، N64 و آتاری ۲۶۰۰</li>
        <li><b>۱۰ بازی آفلاین فوری HTML5</b> داخل خود رام (بدون نیاز به اینترنت!)</li>
        <li>پخش‌کننده LTR بدون بریدگی منوی تنظیمات، صفحه پیش‌فرض روی شبیه‌ساز کنسول</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>⚡ ۶. ArsinHub، بکاپ خودکار SSD، تم‌های AETHERIA و امنیت</h3>
      <ul>
        <li><b>۵ تم هماهنگ AETHERIA</b> در تمام پرتال‌ها (Aurora Neural، Obsidian Frost، Linear Pro، HyperChrome، Kinetic Bento)</li>
        <li><b>بکاپ خودکار تنظیمات روتر روی SSD:</b> کران‌جاب هفتگی + دکمه تک‌کلیک <b>«بکاپ فوری روی SSD»</b> در ArsinHub (ذخیره در <code>/mnt/usb/Backups/</code> با نگهداری ۱۰ نسخه آخر)</li>
        <li><b>امنیت پیش‌فرض:</b> رمز <code>root</code> روی <code>arsin</code>، محدود کردن SSH/ttyd/FTP به شبکه LAN، فایروال <code>synflood_protect</code> + <code>drop_invalid</code></li>
        <li><b>ابزار تک‌کلیک <code>ArsinUSB_Creator v4.5</code>:</b> ساخت کامل ساختار فلش/SSD + موتور آفلاین EmulatorJS + OpenBIOS + ابزار تبدیل PS1 به CHD فقط با یک کلیک در ویندوز!</li>
      </ul>
    </td>
  </tr>
</table>

---

## 🔗 جدول دسترسی سریع سرویس‌ها و پوشه‌های شبکه مغازه (رنج امن `192.168.50.1`)

| سرویس / پوشه | آدرس IP / شبکه | دامنه محلی | اطلاعات ورود |
| :--- | :--- | :--- | :--- |
| **🖥️ ArsinPXE & Repair Shop** | `http://192.168.50.1:8095` (یا `/shop`) | `http://pxe.lan:8095` | بدون رمز |
| **⚡ ArsinHub (داشبورد اصلی + بکاپ)** | `http://192.168.50.1:8888` (یا `/hub`) | `http://arsin.lan:8888` | بدون رمز |
| **📁 ArsinLocalShare (ابر فایل)** | `http://192.168.50.1:8080` (یا `/share`) | `http://share.lan:8080` | `admin` / `admin123` |
| **🎮 ArsinArcade (مرکز بازی آفلاین)** | `http://192.168.50.1:8090` (یا `/play`) | `http://arcade.lan:8090` | بدون رمز |
| **⚙️ OpenWrt LuCI + PassWall2** | `http://192.168.50.1` | `http://router.lan` | `root` / `arsin` |
| **⬇️ AriaNg (دانلود منیجر)** | `http://192.168.50.1/ariang` | `http://dl.lan/ariang` | بدون رمز |
| **💻 Web Terminal (`ttyd`)** | `http://192.168.50.1:7681` | `http://router.lan:7681` | `root` / `arsin` |
| **🧰 پوشه نرم‌افزار و درایور مغازه** | `\\192.168.50.1\Software` • `\Drivers` • `\Tools` | `\\RT-AC68U-Arsin\Software` | `WORKGROUP\arsin` / `arsin123` |
| **💿 پوشه ایمیج‌های بوت PXE** | `\\192.168.50.1\PXE` • `\PXE-ISO` | `\\RT-AC68U-Arsin\PXE` | `WORKGROUP\arsin` / `arsin123` |
| **📡 وای‌فای دو‌باند (2.4G / 5G)** | `ArsinNetwork` / `ArsinNetwork_5G` | — | `AghaVali` |

---

## 📦 دانلود فریمور نهایی (`.trx`) و بسته ساخت فلش (`ArsinUSB_Creator`) از [Releases](../../releases/latest)

1. **`RT-AC68U_CuRom-v4.5.0-WiFi-PXE-Pro-b43next-Linux6.18-full.trx`** — فریمور کامل و نهایی با وای‌فای دو‌باند، Samba 4، NFS، PXE، VPN، ابر فایل و بازی (تاییدشده `HDR0` + `RT-AC68U` + CRC32).
2. **`ArsinUSB_Creator-v4.5.zip`** — نرم‌افزار ویندوزی تک‌کلیک برای آماده‌سازی کامل فلش/SSD (ایجاد تمام پوشه‌ها، کپی آفلاین EmulatorJS v4.2.3 + ۱۸ هسته کنسول، OpenBIOS پلی‌استیشن ۱، ابزار `chdman` تبدیل PS1 و اسکریپت `ArsinShop_PostInstall.bat` بدون فرمت کردن درایو!).

### راهنمای سریع نصب (از OpenWrt یا Asuswrt-Merlin)
- **از OpenWrt فعلی:** وارد `http://192.168.1.1` (یا `192.168.50.1`) -> `System -> Backup / Flash Firmware` -> فایل `.trx` را انتخاب کنید. *(اگر از نسخه ۴.۱ ارتقا می‌دهید، برای اعمال رنج جدید `192.168.50.1` و تنظیمات Samba4/NFS تیک «Keep settings» را بردارید!)*
- **از Asuswrt / Merlin:** از حالت **ASUS Firmware Restoration (CFE MiniWeb)** با نگه داشتن دکمه Reset هنگام روشن کردن روتر و IP ثابت `192.168.1.10` فایل `.trx` را مستقیم فلش کنید.
- **ایمنی ضدبریک ۱۰۰٪:** این رام هیچ‌گاه به پارتیشن‌های `mtd0 (boot/CFE)` و `mtd1 (nvram)` دست نمی‌زند و در هر شرایطی با CFE قابل بازیابی است.
