# Start-Lion-Installer.ps1 - boot the Mac OS X Lion installer in QEMU and install into Lion-installed.qcow2.
# Prereq: run Get-LionISO.ps1 (or get-lion-iso.sh) first to produce Lion-InstallESD.iso (GPT-wrapped).
# Flow: OC picker -> "Mac OS X Install ESD" -> Disk Utility: erase target as Mac OS Extended (Journaled), name "Lion"
#       -> Reinstall Mac OS X -> agree -> pick "Lion" -> Install. Stage 1 ~45 min, reboot, stage 2 ~25 min.
#       Progress bar freezing 15-25 min while disk activity continues is NORMAL (unpacking).
# After reboot pick the target's install entry ("Mac OS X Install Data" / "Lion") in the OC picker for stage 2.
# When Setup Assistant finishes: shut down from the Apple menu, then use Lion-Go.ps1 for daily boots.
# DO NOT CHANGE: -smp 1, accel=tcg, DummyPowerManagement inside OC-Boot.img (README FAQ).
param(
  [string]$InstallISO = '',
  [int]$TargetGB = 24
)
$ErrorActionPreference = 'Stop'
function Fail($m) { Write-Host $m; Read-Host 'Press Enter to close'; exit 1 }
$DIR = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
Set-Location $DIR
$ocHash = '6c8d527bfd89533ee0d3688cdedc5b77b35ba7b526a8ef762cfdab1685d3f1b9'
if (-not (Test-Path 'OC-Boot.img') -or (Get-FileHash 'OC-Boot.img' -Algorithm SHA256).Hash.ToLower() -ne $ocHash) {
  Fail 'OC-Boot.img missing or modified. Restore the original from this repository.'
}
if (-not $InstallISO) {
  $InstallISO = @("$DIR\Lion-InstallESD.iso", "$DIR\lion-iso\Lion-InstallESD.iso") | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $InstallISO -or -not (Test-Path $InstallISO)) { Fail 'Lion-InstallESD.iso not found. Run Get-LionISO.ps1 first.' }
$isoHash = (Get-FileHash $InstallISO -Algorithm SHA256).Hash.ToLower()
if ($isoHash -ne '30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a') {
  Write-Host "WARNING: installer ISO SHA256 $isoHash differs from the verified build; continuing anyway."
}
$QEMU = $null; $QIMG = $null
$cand = @((Join-Path $DIR '..\qemu8\qemu-system-x86_64.exe'), (Join-Path $DIR '..\..\qemu8\qemu-system-x86_64.exe'), 'C:\Program Files\qemu\qemu-system-x86_64.exe', 'C:\qemu\qemu-system-x86_64.exe')
$cmd = Get-Command qemu-system-x86_64.exe -ErrorAction SilentlyContinue
if (-not $cmd) { $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue }
if ($cmd) { $cand = @($cmd.Source) + $cand }
$QEMU = $cand | Where-Object { Test-Path $_ } | Select-Object -First 1
$cand2 = @((Join-Path $DIR '..\qemu8\qemu-img.exe'), (Join-Path $DIR '..\..\qemu8\qemu-img.exe'), 'C:\Program Files\qemu\qemu-img.exe', 'C:\qemu\qemu-img.exe')
$cmd2 = Get-Command qemu-img.exe -ErrorAction SilentlyContinue
if (-not $cmd2) { $cmd2 = Get-Command qemu-img -ErrorAction SilentlyContinue }
if ($cmd2) { $cand2 = @($cmd2.Source) + $cand2 }
$QIMG = $cand2 | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $QEMU -or -not $QIMG) { Fail 'QEMU 8.x (qemu-system-x86_64 + qemu-img) not found. https://www.qemu.org/download/#windows' }
$disk = Join-Path $DIR 'Lion-installed.qcow2'
if (-not (Test-Path $disk)) {
  Write-Host ("creating empty target disk Lion-installed.qcow2 ({0} GB) ..." -f $TargetGB)
  & $QIMG create -f qcow2 $disk "${TargetGB}G"
  if ($LASTEXITCODE -ne 0) { Fail 'qemu-img create failed.' }
}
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
  -drive file="$InstallISO",format=raw,if=ide,index=2,media=disk `
  -vga std -display sdl `
  -device usb-ehci,id=ehci0 -device usb-tablet,bus=ehci0.0 -device usb-kbd,bus=ehci0.0 `
  -netdev user,id=n0 -device e1000,netdev=n0