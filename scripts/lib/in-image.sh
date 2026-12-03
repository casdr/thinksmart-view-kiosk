#!/bin/sh
# Runs inside an Alpine container (arm64, privileged).
# Mounts $IMG, optionally grows the root partition, copies the overlay, then runs $STAGE inside a chroot.
#   IMG      path to the disk image (inside the container)
#   STAGE    path to the stage script to run in the chroot
#   GROW=1   grow partition 2 + filesystem to the end of the image
#   OVERLAY=1  copy /w/overlay into the root filesystem first
set -eu
apk update -q >/dev/null
apk add -q util-linux sfdisk e2fsprogs e2fsprogs-extra >/dev/null

if [ "${GROW:-0}" = 1 ]; then
  echo ", +" | sfdisk -q -N 2 --no-reread "$IMG" >/dev/null
fi
# prints "<start> <size>" (in sectors) of partition N
part() { sfdisk -d "$IMG" | grep 'start=' | sed -n "${1}p" | awk -F'[=,]' '{gsub(/ /,"",$2); gsub(/ /,"",$4); print $2, $4}'; }
# shellcheck disable=SC2046  # "start size" is split into $1 $2 on purpose
set -- $(part 1); P1_START=$1; P1_SIZE=$2
# shellcheck disable=SC2046
set -- $(part 2); P2_START=$1; P2_SIZE=$2
LR=$(losetup -f --show -o $((P2_START*512)) --sizelimit $((P2_SIZE*512)) "$IMG")
LB=$(losetup -f --show -o $((P1_START*512)) --sizelimit $((P1_SIZE*512)) "$IMG")
if [ "${GROW:-0}" = 1 ]; then
  e2fsck -fy "$LR" >/dev/null || true
  resize2fs "$LR" >/dev/null
fi

R=/r; mkdir -p $R
mount "$LR" $R
mount "$LB" $R/boot
mount --bind /dev $R/dev; mount -t proc proc $R/proc; mount -t sysfs sys $R/sys
[ -e $R/etc/resolv.conf ] || [ -L $R/etc/resolv.conf ] && mv $R/etc/resolv.conf $R/etc/resolv.conf.image-build
cp /etc/resolv.conf $R/etc/resolv.conf

cleanup() {
  rm -f $R/etc/resolv.conf $R/tmp/stage.sh
  if [ -e $R/etc/resolv.conf.image-build ] || [ -L $R/etc/resolv.conf.image-build ]; then
    mv $R/etc/resolv.conf.image-build $R/etc/resolv.conf
  fi
  umount $R/sys $R/proc $R/dev $R/boot $R || true
  losetup -d "$LR" "$LB" || true
}
trap cleanup EXIT

if [ "${OVERLAY:-0}" = 1 ]; then
  cp -a /w/overlay/. $R/
  chmod 755 $R/usr/local/bin/*
fi

cp "$STAGE" $R/tmp/stage.sh
chroot $R /bin/sh -eu /tmp/stage.sh
