# Build RT-AC68U_CuRom (.trx) locally on Windows using Docker (Linux x86_64)
param(
    [ValidateSet("all", "full", "lite32m")]
    [string]$Variant = "all"
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

Write-Host "=== Building RT-AC68U_CuRom ($Variant) inside Docker (ubuntu:24.04) ===" -ForegroundColor Cyan

docker run --rm `
    -v "${RepoRoot}:/work" `
    -w /work `
    -e OPENWRT_VER=24.10.8 `
    ubuntu:24.04 `
    bash -c "apt-get update && apt-get install -y build-essential libncurses-dev zlib1g-dev gawk git gettext libssl-dev xsltproc rsync wget curl unzip zstd jq file python3 ca-certificates && chmod +x scripts/check_overlay.sh scripts/build.sh && ./scripts/check_overlay.sh && ./scripts/build.sh $Variant"

if ($LASTEXITCODE -ne 0) {
    throw "Docker firmware build failed with exit code $LASTEXITCODE"
}

Write-Host "=== Build Complete! Firmware files in: $RepoRoot\dist ===" -ForegroundColor Green
Get-ChildItem (Join-Path $RepoRoot "dist") | Format-Table Name, Length, LastWriteTime
