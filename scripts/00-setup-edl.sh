#!/usr/bin/env bash
# Installs bkerler/edl (Qualcomm EDL/Firehose client) into ./edl with its own Python venv.
# Requires: git, Python 3.11+ (3.11 recommended), libusb (macOS: brew install libusb).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON="${PYTHON:-$(command -v python3.11 || command -v python3)}"

if [ ! -d "$ROOT/edl" ]; then
  git clone --depth 1 --recurse-submodules https://github.com/bkerler/edl "$ROOT/edl"
fi

# Upstream at the time of writing misses an import in seriallib.py; add it if needed.
SERIALLIB="$ROOT/edl/edlclient/Library/Connection/seriallib.py"
if grep -q "ModuleType" "$SERIALLIB" && ! grep -q "from types import ModuleType" "$SERIALLIB"; then
  perl -pi -e 's/^import sys$/import sys\nfrom types import ModuleType/' "$SERIALLIB"
fi

"$PYTHON" -m venv "$ROOT/edl/.venv"
"$ROOT/edl/.venv/bin/pip" install -q --upgrade pip
"$ROOT/edl/.venv/bin/pip" install -q -e "$ROOT/edl"
"$ROOT/edl/.venv/bin/edl" --help >/dev/null && echo "OK: $ROOT/edl/.venv/bin/edl"
