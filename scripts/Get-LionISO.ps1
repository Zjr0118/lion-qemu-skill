# Get-LionISO.ps1 - Download the OFFICIAL Apple Mac OS X Lion 10.7 installer and convert it to a raw ISO for QEMU/OpenCore.
# Usage: right-click -> Run with PowerShell, or:  powershell -ExecutionPolicy Bypass -File Get-LionISO.ps1 [-OutDir D:\lion-iso] [-QemuImg C:\qemu\qemu-img.exe] [-SevenZip C:\Progra~1\7-Zip\7z.exe]
# Chain: InstallMacOSX.dmg (Apple CDN) -> 7z (UDIF/HFS+) -> InstallMacOSX.pkg -> XAR TOC byte-exact extract -> InstallESD.dmg -> qemu-img -> Lion-InstallESD.iso
# Resumable: re-run any time; a SHA1-verified InstallESD.dmg already in the dir skips download+extract.
# Needs: QEMU (qemu-img). 7-Zip auto-detected; if absent a portable copy is extracted from the official 7-zip.org installer (no system install).
# Note: the final .iso is GPT-wrapped (Wrap-LionGPT.ps1) so OpenCore 0.6.6 can read it; attach it as media=disk, NOT cdrom. It is NOT an El Torito PC-boot CD.
param(
  [string]$OutDir = '',
  [string]$QemuImg = '',
  [string]$SevenZip = ''
)
$ErrorActionPreference = 'Stop'
function Fail($m) { Write-Host $m; Read-Host 'Press Enter to close'; exit 1 }
$SDIR = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
if (-not $OutDir) { $OutDir = Join-Path $SDIR 'lion-iso' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Set-Location $OutDir
$URL = 'https://updates.cdn-apple.com/2021/macos/041-7683-20210614-E610947E-C7CE-46EB-8860-D26D71F0D3EA/InstallMacOSX.dmg'
$DMG_SIZE = 4720237409
$ESD_SIZE = 4706314020
$ESD_SHA1 = '79e39ccb6f8a8c40e500be55a9bf8de0275bd669'
$curl = "$env:SystemRoot\System32\curl.exe"
if (-not (Test-Path $curl)) { $curl = 'curl' }

# 1) qemu-img
if (-not $QemuImg) {
  $cand = @((Join-Path $SDIR '..\qemu8\qemu-img.exe'), (Join-Path $SDIR '..\..\qemu8\qemu-img.exe'), 'C:\Program Files\qemu\qemu-img.exe', 'C:\qemu\qemu-img.exe')
  $cmd = Get-Command qemu-img.exe -ErrorAction SilentlyContinue
  if (-not $cmd) { $cmd = Get-Command qemu-img -ErrorAction SilentlyContinue }
  if ($cmd) { $cand = @($cmd.Source) + $cand }
  $QemuImg = $cand | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $QemuImg -or -not (Test-Path $QemuImg)) { Fail 'qemu-img.exe not found. Install QEMU (https://www.qemu.org/download/#windows) or pass -QemuImg <path>.' }

# 2) resume check
$haveEsd = (Test-Path 'InstallESD.dmg') -and ((Get-Item 'InstallESD.dmg').Length -eq $ESD_SIZE) -and ((Get-FileHash 'InstallESD.dmg' -Algorithm SHA1).Hash.ToLower() -eq $ESD_SHA1)
if ($haveEsd) {
  Write-Host '[1-3/5] SHA1-verified InstallESD.dmg already present - skipping download and extraction.'
} else {
  # 3) 7z (detect, else portable from official installer)
  if ($SevenZip) { $7z = $SevenZip } else {
    $7z = @('C:\Program Files\7-Zip\7z.exe', 'C:\Program Files (x86)\7-Zip\7z.exe') | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $7z) { $c = Get-Command 7z.exe -ErrorAction SilentlyContinue; if ($c) { $7z = $c.Source } }
    if (-not $7z) {
      $tools = Join-Path $OutDir 'tools'
      $7z = Join-Path $tools '7z\7z.exe'
      if (-not (Test-Path $7z)) {
        Write-Host '[0/5] fetching portable 7-Zip from 7-zip.org (no system install) ...'
        $inst = Join-Path $tools '7z-installer.exe'
        New-Item -ItemType Directory -Force -Path $tools | Out-Null
        & $curl -L --retry 5 -o $inst 'https://www.7-zip.org/a/7z2409-x64.exe'
        if ($LASTEXITCODE -ne 0) { Fail '7-Zip download failed.' }
        & $inst "-o$(Join-Path $tools '7z')" -y | Out-Null
        if (-not (Test-Path $7z)) { Fail '7-Zip portable extraction failed.' }
      }
    }
  }
  # 4) download official dmg (resumable)
  Write-Host '[1/5] downloading official InstallMacOSX.dmg (4.72 GB, resumable) ...'
  if (-not (Test-Path 'InstallMacOSX.dmg') -or (Get-Item 'InstallMacOSX.dmg').Length -ne $DMG_SIZE) {
    & $curl -L -C - --retry 5 --retry-delay 3 -o 'InstallMacOSX.dmg' $URL
    if ($LASTEXITCODE -ne 0) { Fail 'download failed, re-run to resume.' }
  }
  if ((Get-Item 'InstallMacOSX.dmg').Length -ne $DMG_SIZE) { Fail 'download incomplete, re-run to resume.' }
  # 5) extract pkg -> InstallESD.dmg (XAR byte-exact)
  Write-Host '[2/5] extracting InstallMacOSX.pkg from dmg (7z, read-only) ...'
  & $7z x -y 'InstallMacOSX.dmg' | Out-Null
  if ($LASTEXITCODE -ne 0) { Fail '7z failed on dmg.' }
  $pkg = Get-ChildItem -Recurse -Filter '*.pkg' | Select-Object -First 1
  if (-not $pkg) { Fail 'no .pkg found inside dmg.' }
  Write-Host '[3/5] extracting InstallESD.dmg via XAR TOC (byte-exact, SHA1-verified) ...'
  $fs = [System.IO.File]::OpenRead($pkg.FullName)
  $hdr = New-Object byte[] 28
  $fs.Read($hdr, 0, 28) | Out-Null
  if ([System.Text.Encoding]::ASCII.GetString($hdr, 0, 4) -ne 'xar!') { Fail 'not a XAR pkg.' }
  $hsz = [int]$hdr[4] * 256 + [int]$hdr[5]
  $toclen = [int64]0; for ($i = 8; $i -lt 16; $i++) { $toclen = $toclen * 256 + [int64]$hdr[$i] }
  $tb = New-Object byte[] $toclen
  $fs.Read($tb, 0, $toclen) | Out-Null
  $ms = New-Object System.IO.MemoryStream(, $tb)
  $ms.Position = 2
  $ds = New-Object System.IO.Compression.DeflateStream($ms, [System.IO.Compression.CompressionMode]::Decompress)
  $sr = New-Object System.IO.StreamReader($ds)
  [xml]$x = $sr.ReadToEnd()
  $script:target = $null
  function Find-Esd($node) {
    foreach ($c in $node.SelectNodes('file')) {
      if ($c.name -eq 'InstallESD.dmg' -and $c.data) { $script:target = $c }
      Find-Esd $c
    }
  }
  $root = $x.xar.toc; if (-not $root) { $root = $x.DocumentElement }
  Find-Esd $root
  if (-not $target) { Fail 'InstallESD.dmg not in XAR TOC.' }
  $off = [int64]$target.data.offset; $ln = [int64]$target.data.length
  $want = $target.data.'extracted-checksum'.'#text'
  if ($target.data.encoding.style -ne 'application/octet-stream') { Fail 'unexpected compression in XAR entry.' }
  $fs.Seek($hsz + $toclen + $off, 'Begin') | Out-Null
  $outFs = [System.IO.File]::Create((Join-Path $OutDir 'InstallESD.dmg'))
  $sha = [System.Security.Cryptography.SHA1]::Create()
  $buf = New-Object byte[] 4194304
  $left = $ln
  while ($left -gt 0) {
    $n = $fs.Read($buf, 0, [int][Math]::Min([int64]$buf.Length, $left))
    $outFs.Write($buf, 0, $n); $sha.TransformBlock($buf, 0, $n, $null, 0) | Out-Null; $left -= $n
  }
  $sha.TransformFinalBlock($buf, 0, 0) | Out-Null
  $hash = ([BitConverter]::ToString($sha.Hash) -replace '-', '').ToLower()
  $outFs.Close(); $fs.Close()
  if ($hash -ne $want) { Fail 'SHA1 mismatch on InstallESD.dmg.' }
  Write-Host ("  InstallESD.dmg {0} bytes, SHA1 {1} OK" -f $ln, $hash)
  Remove-Item 'InstallMacOSX.dmg' -Force
  Remove-Item $pkg.FullName -Force
}

# 6) convert to raw whole-disk image (fallback to local temp when the target fs refuses qemu-img locks)
Write-Host '[4/5] converting InstallESD.dmg -> raw whole-disk image ...'
& $QemuImg convert -f dmg -O raw 'InstallESD.dmg' 'InstallESD-raw.img' 2>conv.err
if ($LASTEXITCODE -ne 0) {
  Get-Content conv.err | Write-Host
  Write-Host '  direct write failed (filesystem lock?); retrying via local temp dir ...'
  $t = Join-Path ([System.IO.Path]::GetTempPath()) ('lion-iso-' + [guid]::NewGuid().ToString('N') + '.img')
  & $QemuImg convert -f dmg -O raw 'InstallESD.dmg' $t
  if ($LASTEXITCODE -ne 0) { Fail 'qemu-img convert failed.' }
  Move-Item $t 'InstallESD-raw.img' -Force
}
Remove-Item conv.err -ErrorAction SilentlyContinue
Remove-Item 'InstallESD.dmg' -Force
# 7) GPT-wrap the HFS+ volume: the layout OpenCore recognises
$wrap = Join-Path $PSScriptRoot 'Wrap-LionGPT.ps1'
if (-not (Test-Path $wrap)) { Fail 'Wrap-LionGPT.ps1 missing - keep it in the same folder as this script.' }
Write-Host '[5/5] GPT-wrapping HFS+ volume -> Lion-InstallESD.iso ...'
& $wrap -RawIso (Join-Path $OutDir 'InstallESD-raw.img') -Out (Join-Path $OutDir 'Lion-InstallESD.iso')
$got = (Get-FileHash 'Lion-InstallESD.iso' -Algorithm SHA256).Hash.ToLower()
if ($got -ne '30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a') { Fail "wrapped ISO SHA256 mismatch: $got" }
Remove-Item 'InstallESD-raw.img' -Force
Write-Host 'done:'
Get-Item 'Lion-InstallESD.iso' | Select-Object FullName, Length | Format-List
Write-Host $got
Write-Host 'Attach as a HARD DISK (not cdrom): -drive file=Lion-InstallESD.iso,format=raw,if=ide,index=2,media=disk  (OpenCore picker shows Mac OS X Install ESD)'
Read-Host 'Press Enter to close'