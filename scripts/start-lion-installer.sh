#!/usr/bin/env bash
# start-lion-installer.sh - boot the Mac OS X Lion installer in QEMU and install into Lion-installed.qcow2.
# Usage: bash start-lion-installer.sh [path-to-Lion-InstallESD.iso] [target-GB, default 24]
# Prereq: bash get-lion-iso.sh first (produces the GPT-wrapped Lion-InstallESD.iso).
# Flow: OC picker -> "Mac OS X Install ESD" -> Disk Utility: erase target as Mac OS Extended (Journaled), name "Lion"
#       -> Reinstall Mac OS X -> agree -> pick "Lion" -> Install. Stage 1 ~45 min; reboot; pick the target's
#       install entry for stage 2 (~25 min). Progress freezing 15-25 min while the qcow2 grows is NORMAL.
# After Setup Assistant: shut down from the Apple menu, then use lion-go.sh for daily boots.
# DO NOT CHANGE: -smp 1, accel=tcg, DummyPowerManagement inside OC-Boot.img (README FAQ).
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"
fail() { echo "$1" >&2; exit 1; }
ISO="${1:-}"
GB="${2:-24}"
[ -f OC-Boot.img ] || fail 'OC-Boot.img missing. Restore it from the repository.'
[ "$(sha256sum OC-Boot.img | cut -d' ' -f1)" = '6c8d527bfd89533ee0d3688cdedc5b77b35ba7b526a8ef762cfdab1685d3f1b9' ] || fail 'OC-Boot.img modified. Restore the original.'
if [ -z "$ISO" ]; then
  for c in "$DIR/Lion-InstallESD.iso" "$DIR/lion-iso/Lion-InstallESD.iso"; do
    [ -f "$c" ] && ISO="$c" && break
  done
fi
[ -n "$ISO" ] && [ -f "$ISO" ] || fail 'Lion-InstallESD.iso not found. Run get-lion-iso.sh first.'
H="$(sha256sum "$ISO" | cut -d' ' -f1)"
[ "$H" = '30003bba17b11c9c0a6b6cf911ed18b58fda0a51340f11097548d236896dee7a' ] || echo "WARNING: ISO SHA256 $H differs from the verified build; continuing anyway." >&2
QEMU="$(command -v qemu-system-x86_64 || true)"
QIMG="$(command -v qemu-img || true)"
if [ -z "$QEMU" ] || [ -z "$QIMG" ]; then
  for d in "$DIR/../qemu8" "$DIR/../../qemu8" /usr/local/bin; do
    [ -z "$QEMU" ] && [ -x "$d/qemu-system-x86_64" ] && QEMU="$d/qemu-system-x86_64"
    [ -z "$QIMG" ] && [ -x "$d/qemu-img" ] && QIMG="$d/qemu-img"
  done
fi
[ -n "$QEMU" ] && [ -n "$QIMG" ] || fail 'QEMU 8.x (qemu-system-x86_64 + qemu-img) not found. apt install qemu-system-x86 qemu-utils'
if [ ! -f Lion-installed.qcow2 ]; then
  echo "creating empty target disk Lion-installed.qcow2 (${GB} GB) ..."
  "$QIMG" create -f qcow2 Lion-installed.qcow2 "${GB}G"
fi
cp -f OVMF_VARS.fd vars.fd
exec "$QEMU" \
  -machine q35,accel=tcg \
  -nodefaults \
  -cpu Penryn,+ssse3,+sse4.2,+popcnt,+aes,+xsave \
  -smp 1 -m 4096 \
  -device isa-applesmc,osk='ourhardworkbythesewordsguardedpleasedontsteal(c)AppleComputerInc' \
  -drive if=pflash,format=raw,readonly=on,file="$DIR/OVMF_CODE.fd" \
  -drive if=pflash,format=raw,file="$DIR/vars.fd" \
  -drive file="$DIR/OC-Boot.img",format=raw,if=ide,index=0,media=disk \
  -drive file="$DIR/Lion-installed.qcow2",format=qcow2,if=ide,index=1,media=disk \
  -drive file="$ISO",format=raw,if=ide,index=2,media=disk \
  -vga std \
  -device usb-ehci,id=ehci0 -device usb-tablet,bus=ehci0.0 -device usb-kbd,bus=ehci0.0 \
  -netdev user,id=n0 -device e1000,netdev=n0