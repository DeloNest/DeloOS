#!/usr/bin/env bash
# Build the DeloOS installer ISO (needs root and archiso: `sudo pacman -S archiso`).
#
#   sudo iso/build-iso.sh [--out DIR] [--repo URL]
#
# The [deloos] repository comes from out/repo/x86_64 when it was built here
# (build/build-repo.sh), else from the published one on GitHub.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/out/iso"
REPO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --repo) REPO="$2"; shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
[ "$(id -u)" -eq 0 ] || { echo "Run as root (mkarchiso needs it): sudo $0" >&2; exit 1; }
command -v mkarchiso >/dev/null || { echo "Install archiso first: pacman -S archiso" >&2; exit 1; }
if [ -z "$REPO" ]; then
  if [ -f "$ROOT/out/repo/x86_64/deloos.db" ]; then REPO="file://$ROOT/out/repo/x86_64"
  else REPO="https://github.com/DeloNest/DeloOS/releases/download/repo-x86_64"; fi
fi

# The [deloos] packages are verified while the ISO is built: trust DeloOS's key here.
KEYRING="$ROOT/packages/deloos-keyring"
if [ -f "$KEYRING/deloos.gpg" ]; then
  pacman-key --add "$KEYRING/deloos.gpg" >/dev/null
  pacman-key --lsign-key "$(cut -d: -f1 "$KEYRING/deloos-trusted")" >/dev/null
fi

WORK="$(mktemp -d /var/tmp/deloos-iso.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
cp -a "$ROOT/iso/profile" "$WORK/profile"
sed -i "s|@DELOOS_REPO@|$REPO|" "$WORK/profile/pacman.conf"
mkdir -p "$OUT"
echo "==> Building DeloOS ISO with repository $REPO"
mkarchiso -v -w "$WORK/work" -o "$OUT" "$WORK/profile"
# Verify the built airootfs fontconfig cache actually resolves Cairo & Arabic
# (with SOURCE_DATE_EPOCH unset, matching live boot runtime).
AIROOTFS="$WORK/work/x86_64/airootfs"
if [ -d "$AIROOTFS" ] && [ -x "$AIROOTFS/usr/bin/fc-match" ]; then
  CAIRO_MATCH="$(env -u SOURCE_DATE_EPOCH chroot "$AIROOTFS" /usr/bin/fc-match -f '%{family}' Cairo 2>/dev/null || true)"
  AR_MATCH="$(env -u SOURCE_DATE_EPOCH chroot "$AIROOTFS" /usr/bin/fc-match -f '%{family}' ':lang=ar' 2>/dev/null || true)"
  echo "==> Fontconfig check in airootfs: Cairo -> '$CAIRO_MATCH', :lang=ar -> '$AR_MATCH'"
  if [ "$CAIRO_MATCH" != "Cairo" ]; then
    echo "ERROR: Cairo font missing from airootfs fontconfig cache (got '$CAIRO_MATCH')!" >&2
    exit 1
  fi
fi
ls -lh "$OUT"/*.iso
