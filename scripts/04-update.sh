#!/usr/bin/env bash
# Pushes the current checkout to a running display over SSH and installs it with tsv-update
# (same installer the Home Assistant update entity uses). Handy to test changes before a release.
#
# Usage: scripts/04-update.sh <device> [host]
#   host defaults to DEVICE_HOST from devices/<device>.env, then HOSTNAME.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV="${1:?usage: $0 <device> [host]}"
[ -f "$ROOT/devices/$DEV.env" ] || { echo "devices/$DEV.env is missing"; exit 1; }
set -a
# shellcheck source=/dev/null
[ -f "$ROOT/config.env" ] && . "$ROOT/config.env"
# shellcheck source=/dev/null
. "$ROOT/devices/$DEV.env"
set +a
HOST="${2:-${DEVICE_HOST:-$HOSTNAME}}"
USER_AT="${ADMIN_USER:-admin}@$HOST"
VERSION="$(git -C "$ROOT" describe --tags --match 'v*' --always --dirty 2>/dev/null || echo dev)"
read -ra EXTRA <<< "${SSH_OPTS:-}"   # e.g. SSH_OPTS="-o StrictHostKeyChecking=accept-new"
SSH=(ssh -o ConnectTimeout=10 ${EXTRA[@]+"${EXTRA[@]}"} "$USER_AT")   # empty array is "unbound" in bash 3.2

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
COPYFILE_DISABLE=1 tar -czf "$TMP/update.tar.gz" -C "$ROOT" --exclude .DS_Store --exclude "._*" --exclude __pycache__ overlay packages.txt packages-remove.txt
echo "push $VERSION -> $USER_AT"
"${SSH[@]}" 'cat > /tmp/tsv-update.tar.gz' < "$TMP/update.tar.gz"
# Bootstrap: displays built before tsv-update existed get the installer from the archive itself.
"${SSH[@]}" "set -e; cd /tmp && rm -rf tsv-update-src && mkdir tsv-update-src && tar -xzf tsv-update.tar.gz -C tsv-update-src
  sudo python3 tsv-update-src/overlay/usr/local/bin/tsv-update --file /tmp/tsv-update.tar.gz '$VERSION'
  rm -rf tsv-update-src tsv-update.tar.gz"
