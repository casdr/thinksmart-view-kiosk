#!/usr/bin/env bash
# Prepares the Nura image for one display: Wi-Fi, SSH, kiosk (sway + Firefox) and the HA agent.
#
# Usage: scripts/02-prepare-image.sh <device> [extra.env ...]
#   Loads, in this order (later overrides earlier):
#     1. config.env               shared (optional)
#     2. devices/<device>.env     per display
#     3. extra.env ...            optional extra files
# Output: build/<device>-rootfs.img (flashed to userdata)
#
# Two stages:
#   1. build/base-rootfs.img   grown image + packages, cached until the Nura image, package list,
#                              size or stage-base.sh change (REBUILD_BASE=1 forces a rebuild)
#   2. build/<device>-rootfs.img  clone of the base + overlay + per-display config (fast)
# On macOS (APFS) images are cloned with `cp -c`: instant and no extra disk space until changed.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV="${1:?usage: $0 <device> [extra.env ...] (e.g. office)}"; shift
NURA_IMG="${NURA_IMG:-$(ls "$ROOT"/nura/*-qcom-msm8953.img 2>/dev/null | head -1)}"
IMG_SIZE_MIB="${IMG_SIZE_MIB:-4000}"   # userdata partition is 4091 MiB
PACKAGES="${PACKAGES:-$(sed 's/#.*//' "$ROOT/packages.txt" | xargs)}"
PACKAGES_REMOVE="${PACKAGES_REMOVE:-$(sed 's/#.*//' "$ROOT/packages-remove.txt" | xargs)}"
ALPINE="alpine:3.22"

[ -f "$NURA_IMG" ] || { echo "No Nura image found in nura/ (see README)"; exit 1; }

# ---------- configuration ----------
ENV_FILES=()
[ -f "$ROOT/config.env" ] && ENV_FILES+=("$ROOT/config.env")
# "generic" needs no device file: each display names itself after its MAC address on first boot
if [ -f "$ROOT/devices/$DEV.env" ]; then
  ENV_FILES+=("$ROOT/devices/$DEV.env")
elif [ "$DEV" != generic ]; then
  echo "devices/$DEV.env is missing (or use 'generic' for an image for any display)"; exit 1
fi
for f in "$@"; do [ -f "$f" ] || { echo "env file not found: $f"; exit 1; }; ENV_FILES+=("$f"); done
unset HOSTNAME   # bash sets it to this computer's name; only the device file may set it
set -a
for f in ${ENV_FILES[@]+"${ENV_FILES[@]}"}; do   # may be empty (release image); bash 3.2 calls that unbound
  echo "load: ${f#"$ROOT"/}"
  # shellcheck source=/dev/null
  . "$f"
done
set +a

: "${MQTT_PORT:=1883}" "${MQTT_DISCOVERY_PREFIX:=homeassistant}" "${ROTATION:=90}" \
  "${TIMEZONE:=Europe/Amsterdam}" "${ADMIN_USER:=admin}" "${ADMIN_PASSWORD:=}" \
  "${MQTT_USER:=}" "${MQTT_PASSWORD:=}" "${WIFI_MAC:=}" "${BOOT_INFO_SECONDS:=15}" \
  "${UPDATE_REPO=casdr/thinksmart-view-kiosk}" \
  "${WEB_PORT:=8080}" "${WEB_USER:=admin}" "${WEB_PASSWORD:=}" \
  "${WIFI_SSID:=}" "${WIFI_PSK:=}" "${DEVICE_ID:=}" "${DEVICE_NAME:=}" "${HOSTNAME:=}"
# UPDATE_REPO empty = no update checks. No WIFI_SSID: the display starts its Wi-Fi setup network.
# No DEVICE_ID/HOSTNAME: the display names itself after its MAC address (tsv_a1b2c3) on first boot.
# shellcheck disable=SC2034  # exported below via DEVICE_VARS
TSV_VERSION="$(git -C "$ROOT" describe --tags --match 'v*' --always --dirty 2>/dev/null || echo dev)"
# A generic image may leave all of these out (the release image does): they are then set in the
# web interface (SSH key, MQTT broker, dashboard URL). A named display needs them.
: "${SSH_PUBKEY_FILE:=}" "${MQTT_HOST:=}" "${KIOSK_URL:=}"
if [ "$DEV" != generic ]; then
  missing=()
  for v in SSH_PUBKEY_FILE MQTT_HOST KIOSK_URL; do
    [ -n "${!v}" ] || missing+=("$v")
  done
  [ ${#missing[@]} -eq 0 ] || { echo "Missing variables: ${missing[*]}"; exit 1; }
fi
# shellcheck disable=SC2034  # exported below via DEVICE_VARS
SSH_PUBKEY=""
if [ -n "$SSH_PUBKEY_FILE" ]; then
  SSH_PUBKEY_FILE="${SSH_PUBKEY_FILE/#\~/$HOME}"
  [ -f "$SSH_PUBKEY_FILE" ] || { echo "SSH key not found: $SSH_PUBKEY_FILE"; exit 1; }
  # shellcheck disable=SC2034  # exported below via DEVICE_VARS
  SSH_PUBKEY="$(cat "$SSH_PUBKEY_FILE")"
else
  echo "note: no SSH key; SSH stays closed until a key is set in the web interface"
fi
DEVICE_VARS=(SSH_PUBKEY WIFI_SSID WIFI_PSK WIFI_MAC ADMIN_USER ADMIN_PASSWORD MQTT_HOST MQTT_PORT
             MQTT_USER MQTT_PASSWORD MQTT_DISCOVERY_PREFIX ROTATION TIMEZONE DEVICE_ID DEVICE_NAME
             HOSTNAME KIOSK_URL BOOT_INFO_SECONDS UPDATE_REPO TSV_VERSION WEB_PORT WEB_USER WEB_PASSWORD)
export "${DEVICE_VARS[@]}" PACKAGES PACKAGES_REMOVE

clone() { cp -c "$1" "$2" 2>/dev/null || cp "$1" "$2"; }

# run_in_image <image> <stage script> [KEY=VALUE ...] [-- env var names to pass]
run_in_image() {
  local img="$1" stage="$2"; shift 2
  local args=(--rm --privileged -v "$ROOT":/w -e "IMG=/w/${img#$ROOT/}" -e "STAGE=/w/${stage#$ROOT/}")
  while [ $# -gt 0 ]; do
    if [ "$1" = -- ]; then shift; for v in "$@"; do args+=(-e "$v"); done; break; fi
    args+=(-e "$1"); shift
  done
  docker run "${args[@]}" "$ALPINE" sh -eu /w/scripts/lib/in-image.sh
}

mkdir -p "$ROOT/build"

# ---------- stage 1: base image (cached) ----------
BASE="$ROOT/build/base-rootfs.img"
STAMP_WANT="$(printf '%s\n' "$(basename "$NURA_IMG")" "$IMG_SIZE_MIB" "$PACKAGES" "$PACKAGES_REMOVE" \
  "$(shasum -a 256 "$ROOT/scripts/lib/stage-base.sh" "$ROOT/scripts/lib/in-image.sh" | cut -d' ' -f1)" \
  | shasum -a 256 | cut -d' ' -f1)"
STAMP_HAVE="$(cat "$BASE.stamp" 2>/dev/null || true)"
if [ "${REBUILD_BASE:-0}" = 1 ] || [ ! -f "$BASE" ] || [ "$STAMP_WANT" != "$STAMP_HAVE" ]; then
  echo "[stage 1] building base image from $(basename "$NURA_IMG")"
  rm -f "$BASE" "$BASE.stamp"
  clone "$NURA_IMG" "$BASE.tmp"
  truncate -s "${IMG_SIZE_MIB}M" "$BASE.tmp"
  run_in_image "$BASE.tmp" "$ROOT/scripts/lib/stage-base.sh" GROW=1 -- PACKAGES PACKAGES_REMOVE
  mv "$BASE.tmp" "$BASE"
  echo "$STAMP_WANT" > "$BASE.stamp"
else
  echo "[stage 1] base image up to date (REBUILD_BASE=1 to force)"
fi

# ---------- stage 2: per-display image ----------
OUT="$ROOT/build/$DEV-rootfs.img"
echo "[stage 2] $DEV -> ${OUT#$ROOT/}"
rm -f "$OUT"
clone "$BASE" "$OUT.tmp"
chmod 600 "$OUT.tmp"   # contains Wi-Fi and MQTT secrets
run_in_image "$OUT.tmp" "$ROOT/scripts/lib/stage-device.sh" OVERLAY=1 -- "${DEVICE_VARS[@]}"
mv "$OUT.tmp" "$OUT"
echo "OK: $OUT"
