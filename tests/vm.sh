#!/usr/bin/env bash
# Try DeloOS in a virtual machine (QEMU + KVM, no root needed).
#
#   tests/vm.sh live [ISO]        boot the ISO (UEFI) with an empty 40 GB disk
#   tests/vm.sh live-bios [ISO]   same, legacy BIOS
#   tests/vm.sh disk              boot the installed disk (after an install)
#   tests/vm.sh shot FILE.png     screenshot of the running VM (through QMP)
#
# Files live in out/vm/ (disk.qcow2, OVMF variables, QMP socket).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VM="$ROOT/out/vm"; mkdir -p "$VM"
ISO="${2:-$(ls -t "$ROOT"/out/iso/*.iso 2>/dev/null | head -1)}"
OVMF_CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd
OVMF_VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd
# A sparse 40 GB disk: takes only the space actually written.
if command -v qemu-img >/dev/null; then
  DISK="$VM/disk.qcow2"; FMT=qcow2; [ -f "$DISK" ] || qemu-img create -f qcow2 "$DISK" 40G >/dev/null
else
  DISK="$VM/disk.raw"; FMT=raw; [ -f "$DISK" ] || truncate -s 40G "$DISK"
fi
[ -f "$VM/vars.fd" ] || cp "$OVMF_VARS" "$VM/vars.fd"

# A window with 3D when this QEMU has it, else headless (screenshots through QMP).
# DELOOS_VM_GL=0: a plain virtio-vga window (QMP screenshots stay current; with GL they freeze).
if [ "${DELOOS_VM_GL:-1}" = 0 ] && qemu-system-x86_64 -display help 2>/dev/null | grep -qx gtk; then
  display=(-device virtio-vga -display gtk)
elif qemu-system-x86_64 -display help 2>/dev/null | grep -qx gtk \
   && qemu-system-x86_64 -device help 2>/dev/null | grep -q '"virtio-vga-gl"'; then
  display=(-device virtio-vga-gl -display gtk,gl=on)
else
  display=(-vga std -display none)
fi

common=(-enable-kvm -machine q35 -cpu host -smp 4 -m 6G
        -drive "file=$DISK,if=virtio,format=$FMT"
        "${display[@]}"
        -nic user,model=virtio-net-pci
        -device intel-hda -device hda-duplex
        -qmp "unix:$VM/qmp.sock,server,nowait")
uefi=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" -drive "if=pflash,format=raw,file=$VM/vars.fd")

case "${1:-}" in
  live)      exec qemu-system-x86_64 "${common[@]}" "${uefi[@]}" -cdrom "$ISO" -boot d ;;
  # The ISO as a USB stick (what a real machine sees), UEFI, booting from it first.
  usb)       exec qemu-system-x86_64 "${common[@]}" "${uefi[@]}" -device qemu-xhci -device usb-tablet \
               -drive "if=none,id=stick,format=raw,readonly=on,file=$ISO" -device usb-storage,drive=stick,bootindex=0 ;;
  live-bios) exec qemu-system-x86_64 "${common[@]}" -cdrom "$ISO" -boot d ;;
  disk)      exec qemu-system-x86_64 "${common[@]}" "${uefi[@]}" ;;
  shot)      printf '{"execute":"qmp_capabilities"}{"execute":"screendump","arguments":{"filename":"%s.ppm"}}' "$VM/shot" \
               | socat - "UNIX-CONNECT:$VM/qmp.sock" >/dev/null && sleep 0.5 && magick "$VM/shot.ppm" "${2:-$VM/shot.png}" ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
