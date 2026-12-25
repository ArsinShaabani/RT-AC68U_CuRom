#Requires -Version 5.1
<#
  ArsinUSB Creator v4.5 — 1-Click USB / SSD Setup Wizard for RT-AC68U_CuRom
  AETHERIA Aurora Neural Dark UI (Zero external dependencies, built-in Windows Forms)
  Supports both Interactive GUI and silent CLI mode:
    .\ArsinUSB_Creator.ps1 -TargetDrive "E:" -Silent
#>
param(
    [string]$TargetDrive = "",
    [switch]$Silent
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$PayloadDir = Join-Path $ScriptDir 'payload'

function Get-UsbDrives {
    $sysDrive = ($env:SystemDrive).TrimEnd('\').ToUpper()
    $out = @()
    try {
        # Detect removable USB flash drives AND external USB HDD/SSDs via WMI/CIM + DriveInfo
        $usbLetters = @{}
        Get-CimInstance Win32_DiskDrive -ErrorAction SilentlyContinue | Where-Object {
            $_.InterfaceType -eq 'USB' -or $_.MediaType -match 'Removable|External'
        } | ForEach-Object {
            $dd = $_
            Get-CimAssociatedInstance -InputObject $dd -ResultClassName Win32_DiskPartition -ErrorAction SilentlyContinue | ForEach-Object {
                Get-CimAssociatedInstance -InputObject $_ -ResultClassName Win32_LogicalDisk -ErrorAction SilentlyContinue | ForEach-Object {
                    if ($_.DeviceID) { $usbLetters[$_.DeviceID.ToUpper()] = $dd.Model }
                }
            }
        }
        [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady } | ForEach-Object {
            $ltr = $_.Name.TrimEnd('\').ToUpper()
            if ($ltr -eq $sysDrive) { return }
            $isUsb = ($_.DriveType -eq 'Removable') -or $usbLetters.ContainsKey($ltr)
            $freeGB = [math]::Round($_.AvailableFreeSpace / 1GB, 1)
            $totGB  = [math]::Round($_.TotalSize / 1GB, 1)
            $lbl = if ($_.VolumeLabel) { $_.VolumeLabel } else { 'USB Drive' }
            $model = if ($usbLetters.ContainsKey($ltr)) { $usbLetters[$ltr] } else { [string]$_.DriveType }
            $out += [PSCustomObject]@{
                Letter = $ltr
                Label  = $lbl
                FS     = $_.DriveFormat
                FreeGB = $freeGB
                TotalGB = $totGB
                IsUsb  = $isUsb
                Model  = $model
                Display = "$(if($isUsb){'💾 [USB]'}else{'💿 [DISK]'}) $ltr  $lbl  —  $freeGB / $totGB GB ($($_.DriveFormat))  [$model]"
            }
        }
    } catch {}
    return ($out | Sort-Object @{Expression={$_.IsUsb};Descending=$true}, Letter)
}

function Write-Utf8File([string]$Path, [string]$Text, [bool]$CrLf = $true) {
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    $norm = $Text -replace "`r`n", "`n"
    if ($CrLf) { $norm = $norm -replace "`n", "`r`n" }
    [System.IO.File]::WriteAllText($Path, $norm, (New-Object System.Text.UTF8Encoding($false)))
}

function Invoke-UsbInstall {
    param(
        [string]$DriveRoot,
        [bool]$DoFolders = $true,
        [bool]$DoEmulator = $true,
        [bool]$DoBios = $true,
        [bool]$DoShopTools = $true,
        [bool]$DoChdTool = $true,
        [bool]$DoReadmes = $true,
        [scriptblock]$OnProgress = {}
    )

    $root = $DriveRoot.TrimEnd('\') + '\'
    if (-not (Test-Path $root)) { throw "درایو انتخاب‌شده ($root) در دسترس نیست!" }

    $sysDrive = ($env:SystemDrive).TrimEnd('\').ToUpper() + '\'
    if ($root.ToUpper() -eq $sysDrive) { throw "نصب روی درایو ویندوز ($sysDrive) برای ایمنی غیرمجاز است!" }

    & $OnProgress 5 "شروع آماده‌سازی درایو $root (بدون فرمت و بدون حذف فایل‌های قبلی)..."

    # 1. Create Complete Folder Structure
    if ($DoFolders) {
        $dirs = @(
            'PXE\windows',
            'PXE\winpe',
            'PXE\isos',
            'Roms\psx',
            'Roms\sega',
            'Roms\segagg',
            'Roms\nes',
            'Roms\snes',
            'Roms\gba',
            'Roms\gb',
            'Roms\n64',
            'Roms\atari2600',
            'Software',
            'Drivers',
            'Tools',
            'Tools\PS1_CHD_Converter',
            'Backups',
            'arcade\emulatorjs\data',
            'shared',
            'downloads',
            'guest',
            'guest_temp'
        )
        foreach ($d in $dirs) {
            New-Item -ItemType Directory -Force -Path (Join-Path $root $d) | Out-Null
        }
        & $OnProgress 20 "✅ ساختار کامل پوشه‌های روتر (PXE, Roms, Software, Drivers, Tools, Share) ساخته شد."
    }

    # 2. Copy Offline EmulatorJS v4.2.3 Engine + All 18 WASM Cores (9 Consoles)
    if ($DoEmulator) {
        $srcEjs = Join-Path $PayloadDir 'emulatorjs\data'
        $dstEjs = Join-Path $root 'arcade\emulatorjs\data'
        if (Test-Path $srcEjs) {
            & $OnProgress 35 "در حال کپی موتور آفلاین EmulatorJS و ۱۸ هسته کنسول کلاسیک (۱۹.۸ MB)..."
            New-Item -ItemType Directory -Force -Path $dstEjs | Out-Null
            $rc = Start-Process -FilePath 'robocopy.exe' -ArgumentList "`"$srcEjs`" `"$dstEjs`" /E /NFL /NDL /NJH /NJS /R:2 /W:1" -NoNewWindow -Wait -PassThru
            if ($rc.ExitCode -ge 8) { throw "خطا در کپی فایل‌های EmulatorJS (کد $($rc.ExitCode))" }
            & $OnProgress 65 "✅ تمام هسته‌های ۱۰۰٪ آفلاین EmulatorJS (PS1, Sega, NES, SNES, GBA, GB, N64, Atari) کپی شدند."
        } else {
            & $OnProgress 65 "⚠️ پوشه payload\emulatorjs\data یافت نشد (رد شد)."
        }
    }

    # 3. Copy Open-Source Official PS1 OpenBIOS
    if ($DoBios) {
        $srcBios = Join-Path $PayloadDir 'bios\openbios.bin'
        if (Test-Path $srcBios) {
            Copy-Item -Force $srcBios (Join-Path $root 'Roms\psx\openbios.bin')
            & $OnProgress 75 "✅ بایوس متن‌باز رسمی PS1 (openbios.bin) در Roms\psx کپی شد."
        }
    }

    # 4. Copy ArsinShop Post-Install Toolkit
    if ($DoShopTools) {
        $srcBat = Join-Path $PayloadDir 'tools\ArsinShop_PostInstall.bat'
        if (Test-Path $srcBat) {
            Copy-Item -Force $srcBat (Join-Path $root 'Tools\ArsinShop_PostInstall.bat')
            & $OnProgress 82 "✅ ابزار تعمیرات ArsinShop_PostInstall.bat در پوشه Tools کپی شد."
        }
    }

    # 5. Copy PS1 CUE/BIN -> CHD Converter (chdman + Convert_PS1_to_CHD.bat)
    if ($DoChdTool) {
        $srcChd = Join-Path $PayloadDir 'chdtool\chdman.exe'
        $srcConv = Join-Path $ScriptDir 'Convert_PS1_to_CHD.bat'
        $dstConvDir = Join-Path $root 'Tools\PS1_CHD_Converter'
        New-Item -ItemType Directory -Force -Path $dstConvDir | Out-Null
        if (Test-Path $srcChd) { Copy-Item -Force $srcChd (Join-Path $dstConvDir 'chdman.exe') }
        if (Test-Path $srcConv) { Copy-Item -Force $srcConv (Join-Path $dstConvDir 'Convert_PS1_to_CHD.bat') }
        & $OnProgress 90 "✅ ابزار تبدیل بازی‌های PS1 به فرمت بهینه .chd (chdman) کپی شد."
    }

    # 6. Write Helpful Bilingual README.txt Guides in Key Folders
    if ($DoReadmes) {
        Write-Utf8File (Join-Path $root 'README_ArsinCuRom.txt') @"
========================================================================
  ASUS RT-AC68U CuRom v4.5 — راهنمای پوشه‌های USB / SSD روتر
========================================================================

1. PXE\windows\  -> فایل‌های ISO ویندوز ۷/۱۰/۱۱ (بدون نیاز به اکسترکت!) یا پوشه اکسترکت‌شده
2. PXE\winpe\    -> فایل‌های WinPE نجات / ریکاوری / Strelec / Password Changer (.iso یا .wim)
3. PXE\isos\     -> فایل‌های ISO لینوکس Live (Cutefish, Debian, Clonezilla, Ubuntu)
4. Roms\         -> فایل‌های بازی کنسول‌های کلاسیک (psx=.chd/.pbp | sega=.md | nes=.nes | gba=.gba | ...)
5. Software\     -> نرم‌افزارهای مغازه (در نصب ویندوز و Post-Install به‌صورت درایو S: وصل می‌شود)
6. Drivers\      -> درایورپک و درایورهای NVMe/VMD (در نصب ویندوز به‌صورت درایو D: آماده Load Driver است!)
7. Tools\        -> ابزارهای تعمیرات + ArsinShop_PostInstall.bat + تبدیل‌کننده PS1 به CHD (درایو T:)
8. shared\       -> پوشه اشتراک فایل شبکه محلی (ArsinLocalShare :8080 و Samba/FTP)
9. downloads\    -> محل ذخیره دانلودهای شبانه Aria2 / AriaNg
10. arcade\      -> هسته‌های ۱۰۰٪ آفلاین شبیه‌ساز کنسول (EmulatorJS v4.5.3) — حذف نکنید!

آدرس پنل‌ها بعد از اتصال به پورت USB 3.0 روتر:
  • داشبورد اصلی (ArsinHub)      : http://192.168.50.1:8888/
  • ایستگاه PXE و تعمیرات        : http://192.168.50.1:8095/
  • ابر خصوصی (ArsinLocalShare)  : http://192.168.50.1:8080/
  • مرکز بازی (ArsinArcade)      : http://192.168.50.1:8090/
  • دسترسی SMB3 ویندوز ۱۰/۱۱     : \\192.168.50.1\USB  (User: arsin | Pass: arsin123)
"@
        Write-Utf8File (Join-Path $root 'PXE\windows\README.txt') "فایل‌های ISO ویندوز 7 / 10 / 11 (بدون نیاز به اکسترکت) یا پوشه اکسترکت‌شده ویندوز را اینجا کپی کنید.`nمنوی بوت شبکه ArsinPXE به‌صورت خودکار آنها را شناسایی و اجرا می‌کند."
        Write-Utf8File (Join-Path $root 'PXE\winpe\README.txt') "فایل‌های .iso یا .wim ابزارهای نجات (Strelec, Hiren's PE, Active Password Changer) را اینجا کپی کنید."
        Write-Utf8File (Join-Path $root 'PXE\isos\README.txt') "فایل‌های .iso لینوکس (Cutefish, Debian, Kali, Clonezilla, Ubuntu) را اینجا کپی کنید."
        Write-Utf8File (Join-Path $root 'Roms\psx\README.txt') "بازی‌های پلی‌استیشن ۱ را با فرمت .chd یا .pbp اینجا کپی کنید.`nبایوس متن‌باز openbios.bin به‌صورت خودکار آماده است (در صورت تمایل می‌توانید scph5501.bin را هم کنار آن بگذارید).`nبرای تبدیل فایل‌های .cue/.bin به .chd از ابزار Tools\PS1_CHD_Converter\Convert_PS1_to_CHD.bat استفاده کنید."
        & $OnProgress 100 "🎉 تمام مراحل با موفقیت ۱۰۰٪ انجام شد! اکنون می‌توانید فلش/SSD را به پورت USB 3.0 روتر وصل کنید."
    } else {
        & $OnProgress 100 "🎉 نصب کامل شد! اکنون فلش/SSD آماده اتصال به پورت USB 3.0 روتر است."
    }
}

# --- SILENT CLI MODE ---
if ($Silent -and $TargetDrive) {
    Invoke-UsbInstall -DriveRoot $TargetDrive -OnProgress { param($pct, $msg) Write-Host "[$pct%] $msg" }
    exit 0
}

# --- AETHERIA AURORA NEURAL WINFORMS GUI ---
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$bgDark   = [System.Drawing.Color]::FromArgb(10, 11, 28)
$cardBg   = [System.Drawing.Color]::FromArgb(20, 22, 50)
$accent   = [System.Drawing.Color]::FromArgb(139, 92, 246)
$cyan     = [System.Drawing.Color]::FromArgb(6, 182, 212)
$green    = [System.Drawing.Color]::FromArgb(52, 211, 153)
$amber    = [System.Drawing.Color]::FromArgb(251, 191, 36)
$txtMain  = [System.Drawing.Color]::FromArgb(248, 250, 252)
$txtMuted = [System.Drawing.Color]::FromArgb(148, 163, 184)

$form = New-Object System.Windows.Forms.Form
$form.Text = "ArsinUSB Creator v4.5 — سازنده هوشمند USB / SSD برای RT-AC68U CuRom"
$form.Size = New-Object System.Drawing.Size(660, 620)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = $bgDark
$form.ForeColor = $txtMain
$form.RightToLeft = 'Yes'
$form.RightToLeftLayout = $true
$form.Font = New-Object System.Drawing.Font('Tahoma', 9.5)

# Header Banner
$hdr = New-Object System.Windows.Forms.Panel
$hdr.Location = New-Object System.Drawing.Point(16, 14)
$hdr.Size = New-Object System.Drawing.Size(612, 74)
$hdr.BackColor = $cardBg
$form.Controls.Add($hdr)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "⚡ ArsinUSB Creator v4.5 — آماده‌ساز تک‌کلیکه فلش / SSD روتر"
$lblTitle.Font = New-Object System.Drawing.Font('Tahoma', 12, [System.Drawing.FontStyle]::Bold)
$lblTitle.ForeColor = $cyan
$lblTitle.Location = New-Object System.Drawing.Point(14, 12)
$lblTitle.Size = New-Object System.Drawing.Size(584, 26)
$hdr.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = "ساخت خودکار پوشه‌های PXE / Roms / Shop + هسته‌های آفلاین EmulatorJS + بایوس PS1 + ابزار تعمیرات (بدون فرمت!)"
$lblSub.Font = New-Object System.Drawing.Font('Tahoma', 8.3)
$lblSub.ForeColor = $txtMuted
$lblSub.Location = New-Object System.Drawing.Point(14, 42)
$lblSub.Size = New-Object System.Drawing.Size(584, 22)
$hdr.Controls.Add($lblSub)

# Drive Picker Panel
$pnlDrv = New-Object System.Windows.Forms.Panel
$pnlDrv.Location = New-Object System.Drawing.Point(16, 100)
$pnlDrv.Size = New-Object System.Drawing.Size(612, 92)
$pnlDrv.BackColor = $cardBg
$form.Controls.Add($pnlDrv)

$lblDrv = New-Object System.Windows.Forms.Label
$lblDrv.Text = "۱. درایو فلش مموری یا هارد/SSD اکسترنال را انتخاب کنید (درایو C ویندوز برای ایمنی قفل است):"
$lblDrv.Location = New-Object System.Drawing.Point(14, 10)
$lblDrv.Size = New-Object System.Drawing.Size(584, 22)
$lblDrv.ForeColor = $txtMain
$pnlDrv.Controls.Add($lblDrv)

$cmbDrive = New-Object System.Windows.Forms.ComboBox
$cmbDrive.Location = New-Object System.Drawing.Point(14, 36)
$cmbDrive.Size = New-Object System.Drawing.Size(486, 28)
$cmbDrive.DropDownStyle = 'DropDownList'
$cmbDrive.BackColor = $bgDark
$cmbDrive.ForeColor = $txtMain
$pnlDrv.Controls.Add($cmbDrive)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = "🔄 بروزرسانی"
$btnRefresh.Location = New-Object System.Drawing.Point(508, 35)
$btnRefresh.Size = New-Object System.Drawing.Size(90, 28)
$btnRefresh.FlatStyle = 'Flat'
$btnRefresh.BackColor = [System.Drawing.Color]::FromArgb(35, 38, 82)
$btnRefresh.ForeColor = $txtMain
$btnRefresh.FlatAppearance.BorderColor = $accent
$pnlDrv.Controls.Add($btnRefresh)

$lblFsWarn = New-Object System.Windows.Forms.Label
$lblFsWarn.Text = ""
$lblFsWarn.Location = New-Object System.Drawing.Point(14, 67)
$lblFsWarn.Size = New-Object System.Drawing.Size(584, 20)
$lblFsWarn.Font = New-Object System.Drawing.Font('Tahoma', 8)
$lblFsWarn.ForeColor = $amber
$pnlDrv.Controls.Add($lblFsWarn)

# Options Panel
$pnlOpt = New-Object System.Windows.Forms.Panel
$pnlOpt.Location = New-Object System.Drawing.Point(16, 204)
$pnlOpt.Size = New-Object System.Drawing.Size(612, 186)
$pnlOpt.BackColor = $cardBg
$form.Controls.Add($pnlOpt)

$lblOpt = New-Object System.Windows.Forms.Label
$lblOpt.Text = "۲. اجزای قابل نصب روی USB (پیشنهاد: همه تیک‌خورده باشند):"
$lblOpt.Location = New-Object System.Drawing.Point(14, 10)
$lblOpt.Size = New-Object System.Drawing.Size(584, 22)
$lblOpt.ForeColor = $cyan
$pnlOpt.Controls.Add($lblOpt)

function New-OptCheck([string]$text, [int]$y) {
    $cb = New-Object System.Windows.Forms.CheckBox
    $cb.Text = $text
    $cb.Checked = $true
    $cb.Location = New-Object System.Drawing.Point(18, $y)
    $cb.Size = New-Object System.Drawing.Size(576, 23)
    $cb.ForeColor = $txtMain
    $pnlOpt.Controls.Add($cb)
    return $cb
}

$cbFolders = New-OptCheck "📁 ساختار کامل پوشه‌ها (PXE, Roms, Software, Drivers, Tools, shared, downloads, guest)" 36
$cbEjs     = New-OptCheck "🎮 موتور ۱۰۰٪ آفلاین EmulatorJS v4.5.3 + تمام ۱۸ هسته کنسول (PS1, Sega, NES, SNES, GBA, N64...)" 61
$cbBios    = New-OptCheck "💿 بایوس متن‌باز رسمی پلی‌استیشن ۱ (openbios.bin در Roms\psx)" 86
$cbShop    = New-OptCheck "🧰 ابزار تعمیرات و نصب نرم‌افزار مغازه (ArsinShop_PostInstall.bat در Tools)" 111
$cbChd     = New-OptCheck "⚡ مبدل بازی‌های PS1 به فرمت فشرده .CHD (chdman.exe + اسکریپت تک‌کلیکه)" 136
$cbReadme  = New-OptCheck "📖 فایل‌های راهنمای فارسی داخل پوشه‌ها (برای شاگردان مغازه و کاربران)" 161

# Progress & Log
$prog = New-Object System.Windows.Forms.ProgressBar
$prog.Location = New-Object System.Drawing.Point(16, 402)
$prog.Size = New-Object System.Drawing.Size(612, 20)
$prog.Minimum = 0; $prog.Maximum = 100
$form.Controls.Add($prog)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point(16, 430)
$txtLog.Size = New-Object System.Drawing.Size(612, 92)
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(7, 8, 20)
$txtLog.ForeColor = $green
$txtLog.BorderStyle = 'FixedSingle'
$txtLog.Font = New-Object System.Drawing.Font('Tahoma', 8.5)
$form.Controls.Add($txtLog)

# Action Buttons
$btnGo = New-Object System.Windows.Forms.Button
$btnGo.Text = "🚀 ساخت و آماده‌سازی فلش / SSD با یک کلیک"
$btnGo.Location = New-Object System.Drawing.Point(16, 534)
$btnGo.Size = New-Object System.Drawing.Size(446, 38)
$btnGo.FlatStyle = 'Flat'
$btnGo.BackColor = $accent
$btnGo.ForeColor = [System.Drawing.Color]::White
$btnGo.Font = New-Object System.Drawing.Font('Tahoma', 10, [System.Drawing.FontStyle]::Bold)
$btnGo.FlatAppearance.BorderSize = 0
$form.Controls.Add($btnGo)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = "📂 باز کردن فلش"
$btnOpen.Location = New-Object System.Drawing.Point(472, 534)
$btnOpen.Size = New-Object System.Drawing.Size(156, 38)
$btnOpen.FlatStyle = 'Flat'
$btnOpen.BackColor = $cardBg
$btnOpen.ForeColor = $txtMain
$btnOpen.FlatAppearance.BorderColor = $cyan
$btnOpen.Enabled = $false
$form.Controls.Add($btnOpen)

$script:DriveList = @()

function Refresh-Drives {
    $cmbDrive.Items.Clear()
    $script:DriveList = @(Get-UsbDrives)
    foreach ($d in $script:DriveList) { [void]$cmbDrive.Items.Add($d.Display) }
    if ($cmbDrive.Items.Count -gt 0) {
        $cmbDrive.SelectedIndex = 0
        $btnGo.Enabled = $true
        $btnOpen.Enabled = $true
    } else {
        [void]$cmbDrive.Items.Add("⚠️ هیچ فلش یا هارد USB وصل نیست — فلش را وصل کنید و بروزرسانی بزنید")
        $cmbDrive.SelectedIndex = 0
        $btnGo.Enabled = $false
        $btnOpen.Enabled = $false
        $lblFsWarn.Text = ""
    }
}

$cmbDrive.Add_SelectedIndexChanged({
    if ($script:DriveList.Count -gt 0 -and $cmbDrive.SelectedIndex -ge 0 -and $cmbDrive.SelectedIndex -lt $script:DriveList.Count) {
        $sel = $script:DriveList[$cmbDrive.SelectedIndex]
        if ($sel.FS -eq 'FAT32') {
            $lblFsWarn.ForeColor = $amber
            $lblFsWarn.Text = "⚠️ نکته: فرمت این فلش FAT32 است و فایل‌های ISO بالای ۴ گیگابایت (مثل ویندوز ۱۰/۱۱) در آن کپی نمی‌شوند. پیشنهاد: exFAT."
        } else {
            $lblFsWarn.ForeColor = $green
            $lblFsWarn.Text = "✅ فرمت $($sel.FS) عالی است — پشتیبانی کامل از فایل‌های ISO حجیم ویندوز ۱۰/۱۱ روی RT-AC68U CuRom!"
        }
    }
})

$btnRefresh.Add_Click({ Refresh-Drives })

$btnOpen.Add_Click({
    if ($script:DriveList.Count -gt 0 -and $cmbDrive.SelectedIndex -ge 0) {
        $sel = $script:DriveList[$cmbDrive.SelectedIndex]
        Start-Process explorer.exe "$($sel.Letter)\"
    }
})

$btnGo.Add_Click({
    if ($script:DriveList.Count -eq 0 -or $cmbDrive.SelectedIndex -lt 0) { return }
    $sel = $script:DriveList[$cmbDrive.SelectedIndex]
    $ans = [System.Windows.Forms.MessageBox]::Show(
        "ساختار کامل RT-AC68U CuRom روی درایو $($sel.Letter) ($($sel.Label)) کپی شود؟`n(هیچ فایلی پاک یا فرمت نمی‌شود)",
        "تأیید آماده‌سازی USB",
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $btnGo.Enabled = $false
    $txtLog.Clear()
    $prog.Value = 0
    try {
        Invoke-UsbInstall `
            -DriveRoot $sel.Letter `
            -DoFolders $cbFolders.Checked `
            -DoEmulator $cbEjs.Checked `
            -DoBios $cbBios.Checked `
            -DoShopTools $cbShop.Checked `
            -DoChdTool $cbChd.Checked `
            -DoReadmes $cbReadme.Checked `
            -OnProgress {
                param($pct, $msg)
                $prog.Value = [Math]::Min(100, [Math]::Max(0, $pct))
                $txtLog.AppendText("$msg`r`n")
                [System.Windows.Forms.Application]::DoEvents()
            }
        [System.Windows.Forms.MessageBox]::Show(
            "فلش / SSD شما روی درایو $($sel.Letter) با موفقیت آماده شد!`nاکنون می‌توانید فایل‌های ISO و رام‌های بازی را بریزید و به پورت USB 3.0 روتر وصل کنید.",
            "آماده‌سازی کامل شد ✅",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        ) | Out-Null
    } catch {
        $txtLog.AppendText("❌ خطا: $($_.Exception.Message)`r`n")
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "خطا", 'OK', 'Error') | Out-Null
    } finally {
        $btnGo.Enabled = $true
    }
})

Refresh-Drives
$txtLog.AppendText("آماده نصب — فلش مموری یا SSD را وصل کنید و روی دکمه بنفش کلیک کنید.`r`n")
[void]$form.ShowDialog()
