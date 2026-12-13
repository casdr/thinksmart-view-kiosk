#!/usr/bin/env bash
# Build ath10k_core.ko with the patches in kernel/patches/ for the kernel the
# image ships, so the Wi-Fi survives the group-key installs that the
# QCA9379 SDIO firmware never confirms.
#
# Usage: scripts/05-build-ath10k.sh
# Output: overlay/usr/lib/modules/<kernel release>/updates/ath10k_core.ko,
# which the image build and tsv-update install like any overlay file.
# Rebuild it whenever packages.txt or the Nura base brings a new kernel.
#
# KERNEL_TAG is the msm8953-mainline tag that the postmarketOS package
# linux-postmarketos-qcom-msm8953 builds; KERNEL_CONFIG is that kernel's
# config (default: kernel/config-<release>, taken from /proc/config.gz).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KERNEL_TAG="${KERNEL_TAG:-v7.0.9-r0}"
KREL="${KREL:-7.0.9-msm8953}"
KERNEL_CONFIG="${KERNEL_CONFIG:-$ROOT/kernel/config-$KREL}"
ALPINE="${ALPINE:-alpine:3.24}"
OUT="$ROOT/overlay/usr/lib/modules/$KREL/updates"

[ -f "$KERNEL_CONFIG" ] || { echo "missing kernel config: $KERNEL_CONFIG" >&2; exit 1; }
mkdir -p "$OUT" "$ROOT/build/kernel-src"

docker run --rm --platform linux/arm64 \
  -v "$ROOT/kernel":/kernel:ro \
  -v "$KERNEL_CONFIG":/config:ro \
  -v "$ROOT/build/kernel-src":/src \
  -v "$OUT":/out \
  -e KERNEL_TAG="$KERNEL_TAG" -e KREL="$KREL" \
  "$ALPINE" sh -euxc '
apk add -q bash bison clang findutils flex lld llvm make openssl-dev perl python3 patch curl tar xz elfutils-dev build-base linux-headers
cd /src
tarball="linux-$KERNEL_TAG.tar.gz"
if [ ! -f "$tarball" ]; then
  curl -fsSL -o "$tarball.part" "https://codeload.github.com/msm8953-mainline/linux/tar.gz/refs/tags/$KERNEL_TAG"
  mv "$tarball.part" "$tarball"
fi
# Unpack and build inside the container: a bind mount from macOS cannot
# hold the kernel tree (tar fails on its symlinked directories).
mkdir /tree && tar -xzf "$tarball" -C /tree --strip-components=1
cd /tree
for p in /kernel/patches/*.patch; do patch -p1 --forward < "$p"; done
cp /config .config
make ARCH=arm64 LLVM=1 olddefconfig
[ "$(make -s ARCH=arm64 LLVM=1 kernelrelease)" = "$KREL" ] || { echo "kernel release mismatch" >&2; exit 1; }
make ARCH=arm64 LLVM=1 -j"$(nproc)" modules_prepare
# Without a full kernel build there is no Module.symvers, so modpost cannot
# resolve the symbols ath10k uses: KBUILD_MODPOST_WARN turns that into a
# warning. The kernel has no CONFIG_MODVERSIONS, so the module still loads.
make ARCH=arm64 LLVM=1 -j"$(nproc)" KBUILD_MODPOST_WARN=1 M=drivers/net/wireless/ath/ath10k modules
llvm-strip --strip-debug -o /out/ath10k_core.ko drivers/net/wireless/ath/ath10k/ath10k_core.ko
strings /out/ath10k_core.ko | grep "^vermagic="
'
echo "built: ${OUT#"$ROOT"/}/ath10k_core.ko"
