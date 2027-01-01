#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Build a new filesystem in a regular file, never on a supplied device.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
build=$root/build
kernel=$build/kernel/artifacts
builder=$root/rootfs/gs865-rootfs.sh
config=(python3 "$root/scripts/build-config.py")
usage() {
    cat <<'EOF'
Usage: build-rootfs.sh --target sd|ufs [OPTIONS]
  --region NAME            select a Debian mirror region
  --mirror URL             override the main and updates mirror
  --security-mirror URL    override the security mirror
  --suite NAME             Debian suite
  --image-size SIZE        initial filesystem size, e.g. 6G
  --check-host             check prerequisites only (default target: ufs)
  --dry-run                print settings without mounting or writing

Both media use the Debian Server package set and board services.
Run with sudo access. Existing images and UUIDs are not replaced.
EOF
}
die() { printf 'Error: %s\n' "$*" >&2; exit 2; }
target= check=0 dry=0
opts=()
while (($#)); do
    case $1 in
        -h|--help) usage; exit 0 ;;
        --target|--target=*)
            [[ -z $target ]] || die 'specify only one target'
            if [[ $1 == --target ]]; then shift; target=${1:?missing target}; else target=${1#*=}; fi
            [[ $target == sd || $target == ufs ]] || die 'expected sd or ufs'
            ;;
        --region|--mirror|--security-mirror|--suite|--image-size)
            opts+=("$1" "${2:?missing option value}"); shift ;;
        --dry-run) dry=1 ;;
        --check-host) check=1 ;;
        *) die "unknown image option: $1" ;;
    esac
    shift
done
if [[ -z $target && $check == 1 ]]; then target=ufs; fi
[[ -n $target ]] || die '--target sd or --target ufs required'
values=$("${config[@]}" "${opts[@]}" region suite mirror security_mirror image_size)
mapfile -t cfg <<< "$values"
region=${cfg[0]}; suite=${cfg[1]}; mirror=${cfg[2]}; security=${cfg[3]}; size=${cfg[4]}
cache=$build/cache/apt/$suite-arm64
out=$build
if [[ $target == sd ]]; then out=$build/sd; fi
image=$out/root.img
if (( dry )); then
    printf 'profile=server target=%s suite=%s region=%s size=%s\nmirror=%s security-mirror=%s\ncache=%s\nimage=%s\n' \
        "$target" "$suite" "$region" "$size" "$mirror" "$security" "$cache" "$image"
    if [[ $target == ufs ]]; then printf 'uuid=%s/rootfs.uuid\n' "$build"; fi
    exit 0
fi
priv=()
if (( EUID != 0 )); then priv=(sudo); fi
tools=("${priv[@]}" truncate mkfs.ext4 e2fsck blkid mount umount mountpoint depmod sha256sum)
tools+=(debugfs openssl chroot systemctl)
if (( !check )); then
    if [[ -e $build/upstream-linux || -L $build/upstream-linux ||
          ( -d $build/kernel/linux && ! -f $build/kernel/.gs865-managed ) ||
          ( -d $kernel && ! -f $kernel/kernel.release ) ]]; then
        die 'Legacy build/ detected. Unmount and back up images and UUIDs, then clear build/ manually.'
    fi
    [[ $(realpath -m -- "$out") == "$out" && $(realpath -m -- "$cache") == "$cache" ]] || die 'symlinked output or cache directory'
    [[ ! -e $image && ! -L $image ]] || die "output exists: $image"
    if [[ $target == ufs ]]; then
        [[ ! -e $build/rootfs.uuid && ! -L $build/rootfs.uuid ]] || die 'save the existing build/rootfs.uuid with its image first'
        [[ ! -v GS865_ROOTFS_UUID ]] || die 'unset GS865_ROOTFS_UUID before creating a new filesystem'
    fi
fi
for tool in "${tools[@]}"; do command -v "$tool" >/dev/null || die "missing tool: $tool"; done
"$builder" --check-host
if (( check )); then echo "Host tools available: $target"; exit 0; fi
manifest=$(sha256sum < "$kernel/SHA256SUMS")
krel=$(python3 "$root/scripts/kernel_artifacts.py" verify "$kernel")
printf 'Building %s: %s, %s, Linux %s\n' "$image" "$size" "$suite" "$krel"
# Normal builds use sudo only for privileged steps. For a full sudo run,
# return just the new outputs to the caller, not the cache or existing files.
owner=
if (( EUID == 0 )) && [[ -n ${SUDO_UID:-} ]]; then
    [[ $SUDO_UID =~ ^[0-9]+$ && ${SUDO_GID:-} =~ ^[0-9]+$ ]] || die 'invalid sudo user or group'
    owner=$SUDO_UID:$SUDO_GID
fi
if [[ $target == sd && ! -d $out ]]; then
    mkdir -- "$out"
    if [[ -n $owner ]]; then chown -h -- "$owner" "$out"; fi
fi
mkdir -p -- "$cache"
stage=$(mktemp -d "$out/.rootfs.XXXXXXXX")
mp=$stage/mnt
raw=$stage/root.img
cleanup() {
    local rc=$?
    trap - EXIT
    if mountpoint -q "$mp"; then
        if ! "${priv[@]}" umount "$mp"; then
            echo "Could not unmount $mp; keeping $stage for inspection" >&2
            exit 1
        fi
    fi
    # Never recursively remove a mount point, even on interrupted builds.
    if [[ -d $mp ]]; then rmdir -- "$mp" || exit 1; fi
    rm -f -- "$raw" "$stage/rootfs.uuid" "$stage/uuid"
    rmdir -- "$stage" || exit 1
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$mp"
truncate -s "$size" "$raw"
chmod 600 "$raw"
mkfs.ext4 -q -U random -L gs865-root "$raw"
"${priv[@]}" mount -o loop "$raw" "$mp"
mountpoint -q "$mp" || die 'loop mount missing'
# Keep the UUID private to this attempt until all checks succeed.
"${priv[@]}" env GS865_BUILD_DIR="$stage" GS865_APT_CACHE="$cache" "$builder" \
    --region "$region" --suite "$suite" --mirror "$mirror" --security-mirror "$security" \
    --medium "$target" --target "$mp" --stage bootstrap,packages,config,payload,net
"${priv[@]}" mkdir -p "$mp/lib/modules"
"${priv[@]}" cp -a --no-preserve=ownership "$kernel/modules/lib/modules/$krel" "$mp/lib/modules/"
"${priv[@]}" depmod -b "$mp" "$krel"
"${priv[@]}" test -s "$mp/lib/modules/$krel/modules.dep"
[[ $(sha256sum < "$kernel/SHA256SUMS") == "$manifest" ]] || die 'kernel changed during image creation'
printf '%s\n' "${manifest%% *}" | "${priv[@]}" tee "$mp/etc/gs865-kernel.sha256" >/dev/null
"${priv[@]}" "$builder" --medium "$target" --target "$mp" --stage verify --verify-fresh
"${priv[@]}" umount "$mp"
e2fsck -fn "$raw"
if [[ $target == ufs ]]; then
    uuid=$(blkid -p -s UUID -o value "$raw")
    [[ -n $uuid && $(<"$stage/rootfs.uuid") == "$uuid" ]] || die 'root UUID record mismatch'
    fstab=$(debugfs -R 'cat /etc/fstab' "$raw")
    awk -v id="UUID=$uuid" '$2=="/" {n++; if ($1!=id || $3!="ext4") exit 1} END {if(n!=1) exit 1}' <<< "$fstab" || die 'root UUID mismatch in fstab'
    printf '%s\n' "$uuid" > "$stage/uuid"
fi
# Set ownership on the private files before publishing their hard links.
if [[ -n $owner ]]; then
    chown -h -- "$owner" "$raw"
    if [[ $target == ufs ]]; then chown -h -- "$owner" "$stage/uuid"; fi
fi
# Publish on the same filesystem without clobbering concurrent outputs.
ln -T -- "$raw" "$image"
if [[ $target == ufs ]]; then
    if ! ln -T -- "$stage/uuid" "$build/rootfs.uuid"; then
        if [[ $raw -ef $image ]]; then unlink "$image"; fi
        die 'cannot publish UUID record'
    fi
    printf 'UFS root UUID: %s\n' "$uuid"
fi
printf 'Root image: %s\n' "$image"
