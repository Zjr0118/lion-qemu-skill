#!/usr/bin/env bash
# lion-go.sh - one-click daily boot of an ALREADY INSTALLED Mac OS X Lion 10.7.5 disk (Lion-installed.qcow2).
# Put next to OC-Boot.img / OVMF_*.fd / Lion-installed.qcow2 and run: bash lion-go.sh
# Install first with start-lion-installer.sh if you do not have Lion-installed.qcow2 yet.
# DO NOT CHANGE: -smp 1, accel=tcg, and the DummyPowerManagement quirk inside OC-Boot.img (README FAQ).
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"
fail() { echo "$1" >&2; exit 1; }
[ -f OC-Boot.img ] || fail 'OC-Boot.img missing. Restore it from the repository.'
[ "$(sha256sum OC-Boot.img | cut -d' ' -f1)" = '6c8d527bfd89533ee0d3688cdedc5b77b35ba7b526a8ef762cfdab1685d3f1b9' ] || fail 'OC-Boot.img modified. Restore the original.'
[ -f Lion-installed.qcow2 ] || fail 'Lion-installed.qcow2 not found. Run start-lion-installer.sh first.'
QEMU="$(command -v qemu-system-x86_64 || true)"
if [ -z "$QEMU" ]; then
  for c in "$DIR/../qemu8/qemu-system-x86_64" "$DIR/../../qemu8/qemu-system-x86_64" /usr/local/bin/qemu-system-x86_64; do
    [ -x "$c" ] && QEMU="$c" && break
  done
fi
[ -n "$QEMU" ] || fail 'qemu-system-x86_64 not found. Install QEMU 8.x (apt install qemu-system-x86).'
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
  -vga std \
  -device usb-ehci,id=ehci0 -device usb-tablet,bus=ehci0.0 -device usb-kbd,bus=ehci0.0 \
  -netdev user,id=n0 -device e1000,netdev=n0