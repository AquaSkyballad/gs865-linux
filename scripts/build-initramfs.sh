#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
# Everything stays inside the repository (build/ is git-ignored). Paths are fixed;
# symlink them to keep the data elsewhere:
#   build/busybox-aarch64    static arm64 BusyBox
#   build/initrd-<init>.gz   output
usage() {
    cat >&2 <<'EOF'
Usage: build-initramfs.sh [-i|--init init-sd|init-ufs]

  -i, --init NAME   init-sd (SD route, default) or init-ufs (UFS route)
  -f, --force       replace an existing build/initrd-<init>.gz
  -h, --help        this text

The UFS init mounts the internal root by PARTUUID. To build an initramfs for a
board whose root PARTUUID differs from the one committed in boot/init-ufs:

  GS865_ROOT_PARTUUID=$(blkid -s PARTUUID -o value /dev/disk/by-partlabel/userdata) \
      ./scripts/build-initramfs.sh -i init-ufs
EOF
}

init=init-sd
force=0
while (( $# )); do
    case "$1" in
        -i|--init) init="${2:?}"; shift 2 ;;
        -f|--force) force=1; shift ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
        *) echo "Unexpected argument: $1 (paths are fixed, use a symlink)" >&2
           usage; exit 2 ;;
    esac
done
case "$init" in
    init-sd|init-ufs) ;;
    *) echo "Unknown init: $init" >&2; usage; exit 2 ;;
esac

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
busybox_link=$root/build/busybox-aarch64
output_link=$root/build/initrd-$init.gz
busybox=$(realpath -e -- "$busybox_link" 2>/dev/null) || {
    echo "Static arm64 BusyBox not found; expected $busybox_link" >&2
    echo "See docs/en/build.md, section \"Build the initramfs\"." >&2
    exit 1
}
output=$(realpath -m -- "$output_link")
mkdir -p -- "$(dirname -- "$output")"

description=$(LC_ALL=C file -b -- "$busybox")
if [[ $description != *'ARM aarch64'* || ( $description != *'statically linked'* && $description != *'static-pie linked'* ) ]]; then
    echo 'BusyBox must be a statically linked AArch64 executable.' >&2
    exit 1
fi
scratch=$(mktemp -d --tmpdir="$(dirname -- "$output")" .gs865-initramfs.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/root"/{bin,dev,proc,sys,mnt,newroot}
install -m 755 -- "$busybox" "$scratch/root/bin/busybox"
if [ "$init" = init-ufs ]; then
    uuid=${GS865_ROOT_PARTUUID:-$(sed -n 's/^UFS_UUID=//p' "$root/boot/$init" | head -n1)}
    [ -n "$uuid" ] || { echo "Cannot determine the root PARTUUID." >&2; exit 1; }
    sed "s|^UFS_UUID=.*|UFS_UUID=$uuid|" "$root/boot/$init" > "$scratch/root/init"
    chmod 755 -- "$scratch/root/init"
    printf 'UFS root PARTUUID: %s\n' "$uuid" >&2
else
    install -m 755 -- "$root/boot/$init" "$scratch/root/init"
fi
ln -s busybox "$scratch/root/bin/sh"
# Normalise timestamps so two builds of the same inputs are byte-identical.
find "$scratch/root" -exec touch -h -d @0 {} +
(
    cd -- "$scratch/root"
    find . -print0 | LC_ALL=C sort -z | cpio --null -o --quiet -H newc --owner=0:0 --reproducible
) | gzip -n > "$scratch/initrd.gz"
# Atomically publish a complete archive. Without --force an existing file wins.
if (( force )); then
    ln -Tf -- "$scratch/initrd.gz" "$output"
else
    ln -T -- "$scratch/initrd.gz" "$output"
fi
printf 'Initramfs: %s\n' "$output"
