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
[ -f "$VM/disk.qcow2" ] || qemu-img create -f qcow2 "$VM/disk.qcow2" 40G >/dev/null
[ -f "$VM/vars.fd" ] || cp "$OVMF_VARS" "$VM/vars.fd"

common=(-enable-kvm -machine q35 -cpu host -smp 4 -m 6G
        -drive "file=$VM/disk.qcow2,if=virtio,format=qcow2"
        -device virtio-vga-gl -display gtk,gl=on
        -nic user,model=virtio-net-pci
        -device intel-hda -device hda-duplex
        -qmp "unix:$VM/qmp.sock,server,nowait")
uefi=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" -drive "if=pflash,format=raw,file=$VM/vars.fd")

case "${1:-}" in
  live)      exec qemu-system-x86_64 "${common[@]}" "${uefi[@]}" -cdrom "$ISO" -boot d ;;
  live-bios) exec qemu-system-x86_64 "${common[@]}" -cdrom "$ISO" -boot d ;;
  disk)      exec qemu-system-x86_64 "${common[@]}" "${uefi[@]}" ;;
  shot)      printf '{"execute":"qmp_capabilities"}{"execute":"screendump","arguments":{"filename":"%s.ppm"}}' "$VM/shot" \
               | socat - "UNIX-CONNECT:$VM/qmp.sock" >/dev/null && sleep 0.5 && magick "$VM/shot.ppm" "${2:-$VM/shot.png}" ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
