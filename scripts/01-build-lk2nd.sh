#!/usr/bin/env bash
# Builds an AVB1-signed lk2nd for the ThinkSmart View (required because secure boot is enabled).
# Output: build/lk2nd-tsv-signed.img
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LK2ND_REF="${LK2ND_REF:-23.1}"
mkdir -p "$ROOT/build"

docker run --rm -v "$ROOT/build":/out debian:trixie bash -euxc "
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends git ca-certificates make gcc-arm-none-eabi \
    libnewlib-arm-none-eabi device-tree-compiler python3 python3-libfdt python3-pip openssl >/dev/null
  pip3 install -q --break-system-packages pycryptodome pyasn1 pyasn1-modules
  git clone --depth 1 --branch '$LK2ND_REF' https://github.com/msm8916-mainline/lk2nd /src
  cd /src
  make -j\$(nproc) TOOLCHAIN_PREFIX=arm-none-eabi- SIGN_BOOTIMG=1 LK2ND_QCDTBS='' lk2nd-msm8953
  ls -l build-lk2nd-msm8953/
  cp build-lk2nd-msm8953/lk2nd.img /out/lk2nd-tsv-signed.img
"
echo "OK: $ROOT/build/lk2nd-tsv-signed.img"
