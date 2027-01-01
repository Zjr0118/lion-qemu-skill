# Wrap-LionGPT.ps1 - Wrap a raw Lion InstallESD disk image (APM whole-disk, e.g. from qemu-img convert -f dmg)
# into the GPT-wrapped HFS+ layout that OpenCore 0.6.6 recognises ("Mac OS X Install ESD" picker entry).
# Usage: powershell -ExecutionPolicy Bypass -File Wrap-LionGPT.ps1 -RawIso D:\lion-iso\Lion-InstallESD.iso [-Out D:\lion-iso\Lion-InstallESD-GPT.iso]
# Byte-identical to the installer source verified in the Lion QEMU install (SHA256 30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a).
param(
  [string]$RawIso = '',
  [string]$Out = ''
)
$ErrorActionPreference = 'Stop'
function Fail($m) { Write-Host $m; Read-Host 'Press Enter to close'; exit 1 }
if (-not $RawIso -or -not (Test-Path $RawIso)) { Fail 'pass -RawIso <path to raw InstallESD image>.' }
if (-not $Out) { $Out = Join-Path (Split-Path $RawIso -Parent) 'Lion-InstallESD-GPT.iso' }

# --- locate the HFS+ volume by its MDB signature (H+ at 512k+1024); size from the MDB itself ---
$fs = [System.IO.File]::OpenRead($RawIso)
$head = New-Object byte[] 1048576
$fs.Read($head, 0, 1048576) | Out-Null
$mdb = -1
for ($i = 1024; $i -lt 1048576 - 48; $i += 512) {
  if ($head[$i] -eq 0x48 -and $head[$i + 1] -eq 0x2B) { $mdb = $i; break }
}
if ($mdb -lt 0) { Fail 'no HFS+ MDB (H+) found in first 1MB (is this the raw whole-disk image?).' }
$start = [int64]$mdb - 1024
$bs = [uint32]($head[$mdb + 40] * 16777216 + $head[$mdb + 41] * 65536 + $head[$mdb + 42] * 256 + $head[$mdb + 43])
$tb = [uint32]($head[$mdb + 44] * 16777216 + $head[$mdb + 45] * 65536 + $head[$mdb + 46] * 256 + $head[$mdb + 47])
$part = [int64]$bs * $tb
Write-Host ("HFS+ volume: start {0}, blockSize {1}, totalBlocks {2}, {3} bytes" -f $start, $bs, $tb, $part)

# --- crc32 ---
$script:crctab = New-Object 'uint32[]' 256
for ($i = 0; $i -lt 256; $i++) {
  $c = [uint32]$i
  for ($j = 0; $j -lt 8; $j++) { if ($c -band 1) { $c = ([uint32]3988292384) -bxor ($c -shr 1) } else { $c = $c -shr 1 } }
  $script:crctab[$i] = $c
}
function Crc32([byte[]]$b) {
  $c = [uint32]4294967295
  foreach ($x in $b) { $c = $script:crctab[[int](($c -bxor $x) -band 0xFF)] -bxor ($c -shr 8) }
  return [uint32]($c -bxor [uint32]4294967295)
}

# --- output: 1MB lead + partition + 33-sector backup GPT tail ---
$PART_OFF = 1048576
$total = [int64]([Math]::Ceiling(($PART_OFF + $part + 16896) / 512.0)) * 512
$sectors = [int64]($total / 512)
$pf = $PART_OFF / 512; $pl = $pf + ($part / 512) - 1
$o = [System.IO.File]::Create($Out)
$o.SetLength($total)
$o.Seek($PART_OFF, 'Begin') | Out-Null
$fs.Seek($start, 'Begin') | Out-Null
$buf = New-Object byte[] 4194304
$left = $part
while ($left -gt 0) {
  $n = $fs.Read($buf, 0, [int][Math]::Min([int64]$buf.Length, $left))
  if ($n -le 0) { Fail 'unexpected EOF while copying HFS+ volume.' }
  $o.Write($buf, 0, $n); $left -= $n
}
$fs.Close()
$bw = New-Object System.IO.BinaryWriter($o)
# protective MBR
$mbr = New-Object byte[] 512
$mbr[446] = 0; $mbr[447] = 0; $mbr[448] = 2; $mbr[449] = 0; $mbr[450] = 0xEE; $mbr[451] = 0xFF; $mbr[452] = 0xFF; $mbr[453] = 0xFF
$mm = New-Object System.IO.MemoryStream
$wm = New-Object System.IO.BinaryWriter($mm)
$mm.Position = 454; $wm.Write([uint32]1); $wm.Write([uint32][Math]::Min($sectors - 1, [int64]4294967295))
[Array]::Copy($mm.ToArray(), 454, $mbr, 454, 8)
$mbr[510] = 0x55; $mbr[511] = 0xAA
$o.Position = 0; $o.Write($mbr, 0, 512)
# partition entry
$e = New-Object byte[] 128
$typeGuid = [byte[]](0x00, 0x53, 0x46, 0x48, 0x00, 0x00, 0xAA, 0x11, 0xAA, 0x11, 0x00, 0x30, 0x65, 0x43, 0xEC, 0xAC)
$uniqGuid = [byte[]](0x7B, 0x48, 0x54, 0x77, 0xF2, 0xF8, 0x4C, 0x21, 0xB8, 0xE5, 0xD8, 0x7D, 0xBA, 0xD1, 0xC1, 0x52)
$diskGuid = [byte[]](0x6D, 0xF8, 0x11, 0xDC, 0x6F, 0x56, 0x4C, 0x47, 0xA5, 0xEF, 0x55, 0x6D, 0xB9, 0x94, 0x6F, 0x58)
[Array]::Copy($typeGuid, 0, $e, 0, 16); [Array]::Copy($uniqGuid, 0, $e, 16, 16)
$o.Position = 0
$ms = New-Object System.IO.MemoryStream
$bw2 = New-Object System.IO.BinaryWriter($ms)
$bw2.Write([uint64]$pf); $bw2.Write([uint64]$pl)
[Array]::Copy($ms.ToArray(), 0, $e, 32, 16)
$nm = [System.Text.Encoding]::Unicode.GetBytes('Mac OS X Install ESD')
[Array]::Copy($nm, 0, $e, 56, $nm.Length)
$entries = New-Object byte[] 16384
[Array]::Copy($e, 0, $entries, 0, 128)
$ecrc = Crc32 $entries
function MkHdr([uint64]$my, [uint64]$alt, [uint64]$ent, [byte[]]$dg) {
  $h = New-Object byte[] 92
  $sig = [System.Text.Encoding]::ASCII.GetBytes('EFI PART'); [Array]::Copy($sig, 0, $h, 0, 8)
  $m = New-Object System.IO.MemoryStream
  $w = New-Object System.IO.BinaryWriter($m)
  $m.Position = 8; $w.Write([uint32]0x00010000); $w.Write([uint32]92)
  $m.Position = 24; $w.Write([uint64]$my); $w.Write([uint64]$alt); $w.Write([uint64]34); $w.Write([uint64]($sectors - 34))
  $m.Position = 72; $w.Write([uint64]$ent); $w.Write([uint32]128); $w.Write([uint32]128); $w.Write([uint32]$ecrc)
  [Array]::Copy($m.ToArray(), 8, $h, 8, 84)
  [Array]::Copy($dg, 0, $h, 56, 16)
  $hcrc = Crc32 $h
  $m2 = New-Object System.IO.MemoryStream
  $w2 = New-Object System.IO.BinaryWriter($m2)
  $w2.Write([uint32]$hcrc)
  [Array]::Copy($m2.ToArray(), 0, $h, 16, 4)
  return $h
}
$o.Position = 512; $h1 = MkHdr 1 ($sectors - 1) 2 $diskGuid; $o.Write($h1, 0, 92)
$o.Position = 1024; $o.Write($entries, 0, 16384)
$diskGuid2 = [byte[]](0x94, 0x67, 0xBE, 0xE1, 0xEE, 0xF2, 0x4D, 0x24, 0xB5, 0x2E, 0xA0, 0x2D, 0xDA, 0x5B, 0x4C, 0xC5)
$o.Position = ($sectors - 1) * 512; $h2 = MkHdr ($sectors - 1) 1 ($sectors - 33) $diskGuid2; $o.Write($h2, 0, 92)
$o.Position = ($sectors - 33) * 512; $o.Write($entries, 0, 16384)
$o.Close()
Write-Host ("wrapped: {0} ({1} bytes)" -f $Out, (Get-Item $Out).Length)
(Get-FileHash $Out -Algorithm SHA256).Hash