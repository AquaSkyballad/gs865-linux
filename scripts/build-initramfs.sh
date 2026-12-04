#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
if (( $# != 2 )); then
    echo "Usage: $0 <static-arm64-busybox> <new-initrd.gz>" >&2
    exit 2
fi
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
busybox=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
description=$(LC_ALL=C file -b -- "$busybox")
if [[ $description != *'ARM aarch64'* || ( $description != *'statically linked'* && $description != *'static-pie linked'* ) ]]; then
    echo 'BusyBox must be a statically linked AArch64 executable.' >&2
    exit 1
fi
scratch=$(mktemp -d --tmpdir="$(dirname -- "$output")" .gs865-initramfs.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/root"/{bin,dev,proc,sys,mnt,newroot}
install -m 755 -- "$busybox" "$scratch/root/bin/busybox"
install -m 755 -- "$root/boot/init" "$scratch/root/init"
ln -s busybox "$scratch/root/bin/sh"
(
    cd -- "$scratch/root"
    find . -print0 | LC_ALL=C sort -z | cpio --null -o --quiet -H newc --owner=0:0 --reproducible
) | gzip -n > "$scratch/initrd.gz"
# Atomically publish a complete archive, without replacing an existing file.
ln -T -- "$scratch/initrd.gz" "$output"
printf 'Initramfs: %s\n' "$output"
