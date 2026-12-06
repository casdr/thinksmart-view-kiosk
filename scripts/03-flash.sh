#!/usr/bin/env bash
# Flashes lk2nd (boot) and the prepared rootfs (userdata) over EDL.
# Usage: scripts/03-flash.sh <device>
# Put the display in EDL mode first: unplug power, hold both volume keys, plug power back in.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV="${1:?usage: $0 <device>}"
EDL="$ROOT/edl/.venv/bin/edl"
LK2ND="$ROOT/build/lk2nd-tsv-signed.img"
ROOTFS="$ROOT/build/$DEV-rootfs.img"

[ -x "$EDL" ]    || { echo "Missing: $EDL (run scripts/00-setup-edl.sh)"; exit 1; }
[ -f "$LK2ND" ]  || { echo "Missing: $LK2ND (run scripts/01-build-lk2nd.sh)"; exit 1; }
[ -f "$ROOTFS" ] || { echo "Missing: $ROOTFS (run scripts/02-prepare-image.sh $DEV)"; exit 1; }
# With the generic image, give each display its own backup: BACKUP=backup-hallway scripts/03-flash.sh generic
BACKUP="${BACKUP:-backup-$DEV}"
if [ ! -f "$ROOT/$BACKUP/boot.bin" ] && [ "${FORCE:-0}" != 1 ]; then
  echo "No backup found in $BACKUP/. Make one first:"
  echo "  $EDL rl $ROOT/$BACKUP --genxml"
  echo "(or set FORCE=1 to continue anyway)"; exit 1
fi
if [ "$(uname)" = Darwin ]; then
  grep -q '"idProduct" = 36872' <<< "$(ioreg -p IOUSB -l -w0)" || { echo "No device in EDL mode (05c6:9008) found."; exit 1; }
fi

if [ "${YES:-0}" != 1 ]; then
  echo "This overwrites the boot and userdata partitions of '$DEV'. Android will no longer boot."
  read -r -p "Type the device name ($DEV) to continue: " answer
  [ "$answer" = "$DEV" ] || { echo "Aborted."; exit 1; }
fi

"$EDL" w boot "$LK2ND"
"$EDL" w userdata "$ROOTFS"
"$EDL" reset
echo "Done. The display now boots Nura; the first boot takes a few minutes (root filesystem is resized)."
