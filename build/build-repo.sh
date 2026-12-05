#!/usr/bin/env bash
# Build every DeloOS package into one pacman repository.
#
#   build/build-repo.sh [--out DIR] [--only NAME] [--deloway-source URL]
#
#   - packages/*          DeloOS's own packages (deloway-shell, -settings, -meta, -hw-*, icons)
#   - build/aur-packages.txt  AUR packages rebuilt from their AUR recipes
# Output: DIR/x86_64/*.pkg.tar.zst + deloos.db / deloos.files (signed when DELOOS_SIGN_KEY
# names a GPG key). Run as a normal user; makepkg installs build dependencies with sudo
# (the CI container allows it without a password).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/out/repo"
ONLY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --only) ONLY="$2"; shift 2 ;;
    --deloway-source) export DELOWAY_SOURCE="$2"; shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
ARCHDIR="$OUT/x86_64"
WORK="$ROOT/out/work"
mkdir -p "$ARCHDIR" "$WORK"

# DeloOS's own packages need nothing to build (their dependencies matter at install time
# only); AUR packages get their build dependencies installed in CI, never locally.
OWN_FLAGS=(--nodeps --noconfirm --clean --cleanbuild --force)
AUR_FLAGS=(--syncdeps --noconfirm --needed --clean --cleanbuild --force)
[ -n "${CI:-}" ] || AUR_FLAGS=(--nodeps --noconfirm --clean --cleanbuild --force)
SIGN=()
[ -n "${DELOOS_SIGN_KEY:-}" ] && SIGN=(--sign --key "$DELOOS_SIGN_KEY")

build_dir() {     # $1 = directory holding a PKGBUILD, $2.. = makepkg flags
  local dir="$1"; shift
  ( mkdir -p "$WORK/src/$(basename "$dir")" && cd "$dir" && PKGDEST="$ARCHDIR" BUILDDIR="$WORK/build" SRCDEST="$WORK/src/$(basename "$dir")" \
      makepkg "$@" "${SIGN[@]}" )
}

for d in "$ROOT"/packages/*/; do
  n="$(basename "$d")"
  [ -z "$ONLY" ] || [ "$ONLY" = "$n" ] || continue
  echo "==> $n"
  if [ -n "${CI:-}" ]; then       # their build tools only (makedepends), never runtime deps
    mk=$(cd "$d" && makepkg --printsrcinfo | awk '$1 == "makedepends" {print $3}')
    [ -z "$mk" ] || sudo pacman -S --needed --noconfirm $mk
  fi
  build_dir "$d" "${OWN_FLAGS[@]}"
done

while read -r n; do
  [[ -z "$n" || "$n" == \#* ]] && continue
  [ -z "$ONLY" ] || [ "$ONLY" = "$n" ] || continue
  echo "==> $n (AUR)"
  rm -rf "$WORK/aur/$n"
  git clone --depth 1 "https://aur.archlinux.org/$n.git" "$WORK/aur/$n"
  # Upstream signing keys the recipe trusts (validpgpkeys), so makepkg can verify the
  # sources (helium-browser-bin signs its tarball).
  for k in $(cd "$WORK/aur/$n" && makepkg --printsrcinfo | awk '$1 == "validpgpkeys" {print $3}'); do
    gpg --list-keys "$k" >/dev/null 2>&1 \
      || gpg --keyserver hkps://keyserver.ubuntu.com --recv-keys "$k" \
      || gpg --keyserver hkps://keys.openpgp.org --recv-keys "$k" || true
  done
  # One retry: GitHub's raw file host sometimes serves a bad download (checksum fails).
  build_dir "$WORK/aur/$n" "${AUR_FLAGS[@]}" \
    || { echo "==> $n failed, retrying in 30 s"; sleep 30; git -C "$WORK/aur/$n" clean -fdxq; build_dir "$WORK/aur/$n" "${AUR_FLAGS[@]}"; }
  # Later AUR packages may need this one (pamac-aur needs libpamac-aur).
  [ -z "${CI:-}" ] || sudo pacman -U --noconfirm "$ARCHDIR/$n"-[0-9]*.pkg.tar.zst
done < "$ROOT/build/aur-packages.txt"

echo "==> repository database"
( cd "$ARCHDIR" && rm -f deloos.db* deloos.files* && repo-add "${SIGN[@]}" deloos.db.tar.zst ./*.pkg.tar.zst >/dev/null )
ls -1 "$ARCHDIR"
