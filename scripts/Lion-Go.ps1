# Lion-Go.ps1 - one-click daily boot of an ALREADY INSTALLED macOS X Lion 10.7.5 disk (Lion-installed.qcow2).
# Put this file next to OC-Boot.img / OVMF_*.fd / Lion-installed.qcow2, right-click -> Run with PowerShell.
# Install first with Start-Lion-Installer.ps1 if you do not have Lion-installed.qcow2 yet.
# DO NOT CHANGE: -smp 1, accel=tcg, and the DummyPowerManagement quirk inside OC-Boot.img (see README FAQ).
$ErrorActionPreference = 'Stop'
function Fail($m) { Write-Host $m; Read-Host 'Press Enter to close'; exit 1 }
$DIR = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
Set-Location $DIR
$ocHash = '6c8d527bfd89533ee0d3688cdedc5b77b35ba7b526a8ef762cfdab1685d3f1b9'
if (-not (Test-Path 'OC-Boot.img') -or (Get-FileHash 'OC-Boot.img' -Algorithm SHA256).Hash.ToLower() -ne $ocHash) {
  Fail 'OC-Boot.img missing or modified. Restore the original from this repository.'
}
$disk = Join-Path $DIR 'Lion-installed.qcow2'
if (-not (Test-Path $disk)) { Fail 'Lion-installed.qcow2 not found. Run Start-Lion-Installer.ps1 first to install Lion.' }
$QEMU = $null
$cand = @((Join-Path $DIR '..\qemu8\qemu-system-x86_64.exe'), (Join-Path $DIR '..\..\qemu8\qemu-system-x86_64.exe'), 'C:\Program Files\qemu\qemu-system-x86_64.exe', 'C:\qemu\qemu-system-x86_64.exe')
$cmd = Get-Command qemu-system-x86_64.exe -ErrorAction SilentlyContinue
if (-not $cmd) { $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue }
if ($cmd) { $cand = @($cmd.Source) + $cand }
$QEMU = $cand | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $QEMU) { Fail 'qemu-system-x86_64 not found. Install QEMU 8.x (https://www.qemu.org/download/#windows).' }
Copy-Item 'OVMF_VARS.fd' 'vars.fd' -Force
$OSK = 'ourhardworkbythesewordsguardedpleasedontsteal(c)AppleComputerInc'
$ErrorActionPreference = 'Continue'
& $QEMU `
  -machine q35,accel=tcg `
  -nodefaults `
  -cpu Penryn,+ssse3,+sse4.2,+popcnt,+aes,+xsave `
  -smp 1 -m 4096 `
  -device isa-applesmc,osk="$OSK" `
  -drive if=pflash,format=raw,readonly=on,file="$DIR\OVMF_CODE.fd" `
  -drive if=pflash,format=raw,file="$DIR\vars.fd" `
  -drive file="$DIR\OC-Boot.img",format=raw,if=ide,index=0,media=disk `
  -drive file="$disk",format=qcow2,if=ide,index=1,media=disk `
  -vga std -display sdl `
  -device usb-ehci,id=ehci0 -device usb-tablet,bus=ehci0.0 -device usb-kbd,bus=ehci0.0 `
  -netdev user,id=n0 -device e1000,netdev=n0