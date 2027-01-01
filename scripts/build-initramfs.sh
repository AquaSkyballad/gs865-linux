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

For UFS, build the ext4 root first. The UUID comes from build/root.img,
GS865_ROOTFS_UUID or, if neither is present, build/rootfs.uuid. An explicit
UUID must agree with the image. Use the filesystem UUID, not the GPT PARTUUID.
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

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# Never let a stale cache hide a broken image or a failed explicit lookup.
resolve_root_uuid() {
    local image=$root/build/root.img explicit=${GS865_ROOTFS_UUID-}
    if [[ -v GS865_ROOT_PARTUUID ]]; then
        die 'GS865_ROOT_PARTUUID is not supported. Use GS865_ROOTFS_UUID with the ext4 UUID.'
    fi
    if [[ -e $image || -L $image ]]; then
        [[ -f $image && -r $image ]] || die "Not a readable root image: $image"
        [[ $(blkid -p -s TYPE -o value "$image") == ext4 ]] || die "Expected a raw ext4 filesystem: $image"
        uuid=$(blkid -p -s UUID -o value "$image") || die "Missing filesystem UUID: $image"
        if [[ -v GS865_ROOTFS_UUID && ${explicit,,} != "${uuid,,}" ]]; then
            die "GS865_ROOTFS_UUID does not match $image"
        fi
    elif [[ -v GS865_ROOTFS_UUID ]]; then
        uuid=$explicit
    elif [[ -f $uuid_file ]]; then
        uuid=$(<"$uuid_file")
    else
        die 'Build an ext4 build/root.img first, supply GS865_ROOTFS_UUID, or restore build/rootfs.uuid.'
    fi
    uuid=${uuid,,}
    [[ $uuid =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ && ${uuid//[-0]/} ]] ||
        die 'Invalid or empty ext4 filesystem UUID'
}

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
uuid_file=$root/build/rootfs.uuid
if [[ $init == init-ufs ]]; then resolve_root_uuid; fi
busybox_link=$root/build/busybox-aarch64
output_link=$root/build/initrd-$init.gz
busybox=$(realpath -e -- "$busybox_link" 2>/dev/null) || {
    echo "Static arm64 BusyBox not found; expected $busybox_link" >&2
    echo "See docs/en/getting-started.md, section 3.4 (BusyBox)." >&2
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
uuid_tmp=
trap 'rm -rf -- "$scratch"; if [[ -n $uuid_tmp ]]; then rm -f -- "$uuid_tmp"; fi' EXIT
mkdir -p "$scratch/root"/{bin,dev,proc,sys,mnt,newroot}
install -m 755 -- "$busybox" "$scratch/root/bin/busybox"
install -m 755 -- "$root/boot/$init" "$scratch/root/init"
if [[ $init == init-ufs ]]; then
    printf '%s\n' "$uuid" > "$scratch/root/rootfs.uuid"
    chmod 644 "$scratch/root/rootfs.uuid"
    if [[ -e $uuid_file || -L $uuid_file ]]; then
        [[ -f $uuid_file && ! -L $uuid_file && $(<"$uuid_file") == "$uuid" ]] ||
            die 'Existing build/rootfs.uuid does not match; restore the matching image and UUID together.'
    else
        uuid_tmp=$(mktemp "$uuid_file.XXXXXXXX")
        install -m 644 "$scratch/root/rootfs.uuid" "$uuid_tmp"
    fi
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
if [[ $init == init-ufs ]]; then
    if [[ -n $uuid_tmp ]]; then ln -T -- "$uuid_tmp" "$uuid_file"; fi
    printf 'UFS root filesystem UUID: %s\n' "$uuid" >&2
fi
printf 'Initramfs: %s\n' "$output"
