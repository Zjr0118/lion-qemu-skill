#!/usr/bin/env bash
# get-lion-iso.sh - Download the OFFICIAL Apple Mac OS X Lion 10.7 installer and produce the GPT-wrapped ISO OpenCore recognises.
# Usage: bash get-lion-iso.sh [output-dir] [existing-raw-image]
#   no 2nd arg : full chain  InstallMacOSX.dmg (Apple CDN) -> 7z -> pkg -> XAR extract -> InstallESD.dmg -> qemu-img raw -> GPT wrap -> Lion-InstallESD.iso
#   2nd arg    : wrap-only   GPT-wrap an existing raw whole-disk image (e.g. from qemu-img convert -f dmg) in seconds
# Resumable: re-run any time; a SHA1-verified InstallESD.dmg already in the dir skips download+extract.
# Needs: curl, 7z (p7zip-full), python3, qemu-img (qemu-utils). Auto-installed via apt when missing.
# Attach the result as a HARD DISK, not cdrom: -drive file=Lion-InstallESD.iso,format=raw,if=ide,index=2,media=disk
set -euo pipefail
OUT="${1:-$(pwd)/lion-iso}"
RAW_ARG="${2:-}"
URL="https://updates.cdn-apple.com/2021/macos/041-7683-20210614-E610947E-C7CE-46EB-8860-D26D71F0D3EA/InstallMacOSX.dmg"
DMG_SIZE=4720237409
ESD_SIZE=4706314020
ESD_SHA1=79e39ccb6f8a8c40e500be55a9bf8de0275bd669
ISO_SHA256=30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a
mkdir -p "$OUT"; cd "$OUT"
need() { command -v "$1" >/dev/null 2>&1; }
if ! need python3; then
  if need apt-get; then sudo apt-get update -qq; sudo apt-get install -y -qq python3; else echo "Missing python3."; exit 1; fi
fi
OWN_RAW=0
if [ -n "$RAW_ARG" ] && [ -f "$RAW_ARG" ]; then
  RAW="$RAW_ARG"
  echo "[wrap-only] using existing raw image: $RAW"
else
  if ! need qemu-img; then
    if need apt-get; then sudo apt-get install -y -qq qemu-utils; else echo "Missing qemu-img (qemu-utils)."; exit 1; fi
  fi
  HAVE_ESD=0
  if [ -f InstallESD.dmg ] && [ "$(stat -c%s InstallESD.dmg)" -eq "$ESD_SIZE" ] && [ "$(sha1sum InstallESD.dmg | cut -d' ' -f1)" = "$ESD_SHA1" ]; then
    HAVE_ESD=1
    echo "[1-3/5] SHA1-verified InstallESD.dmg already present - skipping download and extraction."
  fi
  if [ "$HAVE_ESD" -eq 0 ]; then
    if ! need 7z; then
      if need apt-get; then sudo apt-get install -y -qq p7zip-full; else echo "Missing 7z (p7zip-full)."; exit 1; fi
    fi
    echo "[1/5] downloading official InstallMacOSX.dmg (4.72 GB, resumable) ..."
    if [ ! -f InstallMacOSX.dmg ] || [ "$(stat -c%s InstallMacOSX.dmg)" -ne "$DMG_SIZE" ]; then
      curl -L -C - --retry 5 --retry-delay 3 -o InstallMacOSX.dmg "$URL"
    fi
    [ "$(stat -c%s InstallMacOSX.dmg)" -eq "$DMG_SIZE" ] || { echo "download incomplete, re-run to resume"; exit 1; }
    echo "[2/5] extracting InstallMacOSX.pkg from dmg (7z, read-only) ..."
    7z x -y InstallMacOSX.dmg >/dev/null
    PKG="$(find . -maxdepth 3 -name '*.pkg' | head -1)"
    [ -n "$PKG" ] || { echo "no .pkg found inside dmg"; exit 1; }
    echo "[3/5] extracting InstallESD.dmg via XAR TOC (byte-exact, SHA1-verified) ..."
    python3 - "$PKG" <<'PY'
import struct, zlib, hashlib, sys, xml.etree.ElementTree as ET
pkg = sys.argv[1]; out = 'InstallESD.dmg'
f = open(pkg, 'rb'); h = f.read(28)
assert h[:4] == b'xar!', 'not a XAR pkg'
hsz = struct.unpack('>H', h[4:6])[0]; toclen = struct.unpack('>Q', h[8:16])[0]
root = ET.fromstring(zlib.decompress(f.read(toclen)))
toc = root.find('toc') if root.find('toc') is not None else root
target = None
def walk(n):
    global target
    for c in n.findall('file'):
        if c.findtext('name') == 'InstallESD.dmg' and c.find('data') is not None:
            target = c
        walk(c)
walk(toc)
assert target is not None, 'InstallESD.dmg not in XAR TOC'
d = target.find('data')
off = int(d.findtext('offset')); ln = int(d.findtext('length'))
want = d.findtext('extracted-checksum')
assert d.find('encoding').get('style') == 'application/octet-stream', 'unexpected compression'
f.seek(hsz + toclen + off)
sha = hashlib.sha1(); left = ln
with open(out, 'wb') as o:
    while left:
        b = f.read(min(1 << 22, left)); o.write(b); sha.update(b); left -= len(b)
assert sha.hexdigest() == want, 'SHA1 mismatch'
print('  InstallESD.dmg', ln, 'bytes, SHA1', sha.hexdigest(), 'OK')
PY
    rm -f InstallMacOSX.dmg "$PKG"
  fi
  echo "[4/5] converting InstallESD.dmg -> raw whole-disk image ..."
  if ! qemu-img convert -f dmg -O raw InstallESD.dmg InstallESD-raw.img 2>conv.err; then
    cat conv.err >&2
    echo "  direct write failed (filesystem lock?); retrying via local temp dir ..."
    T="$(mktemp "${TMPDIR:-/tmp}/lion-iso-XXXXXX.img")"
    qemu-img convert -f dmg -O raw InstallESD.dmg "$T"
    mv -f "$T" InstallESD-raw.img
  fi
  rm -f conv.err InstallESD.dmg
  RAW=InstallESD-raw.img
  OWN_RAW=1
fi
echo "[5/5] GPT-wrapping HFS+ volume -> Lion-InstallESD.iso ..."
python3 - "$RAW" <<'PY'
import struct, sys, binascii, hashlib
raw = sys.argv[1]; out = 'Lion-InstallESD.iso'
f = open(raw, 'rb'); h = f.read(1 << 20)
mdb = -1
for i in range(1024, len(h) - 48, 512):
    if h[i:i+2] == b'H+':
        mdb = i; break
assert mdb >= 0, 'no HFS+ MDB found in first 1MB'
start = mdb - 1024
bs, tb = struct.unpack('>II', h[mdb+40:mdb+48])
part = bs * tb
print('  HFS+ volume: start', start, 'blockSize', bs, 'totalBlocks', tb, 'bytes', part)
PART = 1 << 20
total = ((PART + part + 16896 + 511) // 512) * 512
sectors = total // 512
pf = PART // 512; pl = pf + part // 512 - 1
o = open(out, 'wb'); o.truncate(total); o.seek(PART); f.seek(start)
left = part
while left:
    b = f.read(min(1 << 22, left)); assert b, 'unexpected EOF'; o.write(b); left -= len(b)
f.close()
crc = lambda b: binascii.crc32(b) & 0xFFFFFFFF
mbr = bytearray(512)
mbr[446:454] = bytes([0, 0, 2, 0, 0xEE, 0xFF, 0xFF, 0xFF])
mbr[454:462] = struct.pack('<II', 1, min(sectors - 1, 0xFFFFFFFF))
mbr[510:512] = b'\x55\xaa'
e = bytearray(128)
e[0:16] = bytes([0x00, 0x53, 0x46, 0x48, 0x00, 0x00, 0xAA, 0x11, 0xAA, 0x11, 0x00, 0x30, 0x65, 0x43, 0xEC, 0xAC])
e[16:32] = bytes([0x7B, 0x48, 0x54, 0x77, 0xF2, 0xF8, 0x4C, 0x21, 0xB8, 0xE5, 0xD8, 0x7D, 0xBA, 0xD1, 0xC1, 0x52])
e[32:48] = struct.pack('<QQ', pf, pl)
nm = 'Mac OS X Install ESD'.encode('utf-16-le'); e[56:56+len(nm)] = nm
entries = bytearray(16384); entries[0:128] = e
ecrc = crc(bytes(entries))
DG1 = bytes([0x6D, 0xF8, 0x11, 0xDC, 0x6F, 0x56, 0x4C, 0x47, 0xA5, 0xEF, 0x55, 0x6D, 0xB9, 0x94, 0x6F, 0x58])
DG2 = bytes([0x94, 0x67, 0xBE, 0xE1, 0xEE, 0xF2, 0x4D, 0x24, 0xB5, 0x2E, 0xA0, 0x2D, 0xDA, 0x5B, 0x4C, 0xC5])
def hdr(my, alt, ent, dg):
    x = bytearray(92)
    x[0:8] = b'EFI PART'
    x[8:12] = struct.pack('<I', 0x00010000); x[12:16] = struct.pack('<I', 92)
    x[24:32] = struct.pack('<Q', my); x[32:40] = struct.pack('<Q', alt)
    x[40:48] = struct.pack('<Q', 34); x[48:56] = struct.pack('<Q', sectors - 34)
    x[56:72] = dg
    x[72:80] = struct.pack('<Q', ent); x[80:84] = struct.pack('<I', 128)
    x[84:88] = struct.pack('<I', 128); x[88:92] = struct.pack('<I', ecrc)
    x[16:20] = struct.pack('<I', crc(bytes(x)))
    return bytes(x)
o.seek(0); o.write(mbr)
o.seek(512); o.write(hdr(1, sectors - 1, 2, DG1))
o.seek(1024); o.write(entries)
o.seek((sectors - 1) * 512); o.write(hdr(sectors - 1, 1, sectors - 33, DG2))
o.seek((sectors - 33) * 512); o.write(entries)
o.close()
sha = hashlib.sha256()
with open(out, 'rb') as g:
    while True:
        b = g.read(1 << 22)
        if not b: break
        sha.update(b)
print('  wrapped', total, 'bytes, SHA256', sha.hexdigest())
assert sha.hexdigest() == '30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a', 'ISO SHA256 mismatch'
PY
if [ "$OWN_RAW" -eq 1 ]; then rm -f "$RAW"; fi
echo "done:"
ls -la Lion-InstallESD.iso
sha256sum Lion-InstallESD.iso
echo "Attach as a HARD DISK (not cdrom): -drive file=Lion-InstallESD.iso,format=raw,if=ide,index=2,media=disk  (OpenCore picker shows 'Mac OS X Install ESD')"