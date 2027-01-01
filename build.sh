#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Unified entry point for the GS865 build tools.
set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
config=(python3 "$ROOT/scripts/build-config.py")

usage() {
    cat <<'EOF'
Usage: ./build.sh COMMAND [OPTIONS]

Commands:
  sd|ufs [OPTIONS]              build and verify a fresh Server image set
  check                         check build tools, SD/UFS packaging tools and repository inputs
  status                        show available cached sources and artifacts
  config [KEY ...]              show effective settings, or selected values
  fetch [--offline]             cache pinned Linux sources and prepare BusyBox
  busybox [--offline]           reuse or download Debian busybox-static:arm64
  kernel [OPTIONS]              run scripts/build-kernel.sh
  verify-kernel [DIR]           verify kernel artifacts and print their release
  initramfs --target NAME [OPTIONS]
                                build init-sd or init-ufs
  sd-boot check-tools|pack|verify
                                package or check the SD boot partition only
  rootfs --target sd|ufs [OPTIONS]
                                build a host-side Debian root.img only

Settings: build.conf and sources.conf; optional overrides in local.conf.
Only fetch, kernel and busybox support --offline. Build commands do not
flash devices. Back up images before clearing legacy build/.

Examples:
  ./build.sh check
  ./build.sh status
  ./build.sh sd --dry-run
  ./build.sh ufs --check-host
  ./build.sh kernel --incremental
  ./build.sh initramfs --target ufs --force
  ./build.sh rootfs --target ufs --check-host
  ./build.sh rootfs --target sd --dry-run
EOF
}

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 2
}

need_file() {
    local label=$1 path=$2
    if [[ -f $path && ! -L $path ]]; then
        printf '[ready]   %-20s %s\n' "$label" "${path#"$ROOT"/}"
        return 0
    fi
    printf '[missing] %-20s %s\n' "$label" "${path#"$ROOT"/}"
    return 1
}

need_dir() {
    local label=$1 path=$2
    if [[ -d $path ]]; then
        printf '[ready]   %-20s %s\n' "$label" "${path#"$ROOT"/}"
        return 0
    fi
    printf '[missing] %-20s %s\n' "$label" "${path#"$ROOT"/}"
    return 1
}

status() {
    local missing=0 image_uuid recorded_uuid= release suite repo base
    printf 'GS865 build status\n\n'

    suite=$("${config[@]}" suite)
    repo=$("${config[@]}" linux_repo)
    base=$(<"$ROOT/kernel/base-commit")
    case $repo in
        /*|file:///*) repo=${repo#file://} ;;
        *) repo=$ROOT/build/cache/linux.git ;;
    esac
    if [[ -d $repo ]] && GIT_NO_LAZY_FETCH=1 git -C "$repo" cat-file -e "$base^{commit}" 2>/dev/null; then
        printf '[ready]   %-20s %s\n' 'Linux source' "$repo"
    else
        printf '[missing] %-20s %s\n' 'Linux source' "$base"
        missing=1
    fi
    need_file 'BusyBox package' "$ROOT/build/cache/busybox/$suite/package.deb" || :
    need_dir 'APT cache' "$ROOT/build/cache/apt/$suite-arm64" || :
    if release=$(python3 "$ROOT/scripts/kernel_artifacts.py" verify); then
        printf '[ready]   %-20s %s\n' 'kernel artifacts' "$release"
    else
        printf '[invalid] %-20s %s\n' 'kernel artifacts' 'build/kernel/artifacts'
        missing=1
    fi
    need_file 'BusyBox' "$ROOT/build/busybox-aarch64" || missing=1
    need_file 'SD initramfs' "$ROOT/build/initrd-init-sd.gz" || missing=1
    need_file 'UFS initramfs' "$ROOT/build/initrd-init-ufs.gz" || missing=1
    need_file 'SD boot image' "$ROOT/build/sd/boot.fat32.img" || :
    need_file 'SD boot checksum' "$ROOT/build/sd/boot.fat32.img.sha256" || :
    need_file 'SD root image' "$ROOT/build/sd/root.img" || :
    need_file 'UFS root image' "$ROOT/build/root.img" || missing=1
    need_file 'UFS UUID record' "$ROOT/build/rootfs.uuid" || missing=1
    need_dir 'fastboot package' "$ROOT/build/fastboot" || missing=1

    if command -v blkid >/dev/null 2>&1 && [[ -f $ROOT/build/root.img ]]; then
        image_uuid=$(blkid -p -s UUID -o value "$ROOT/build/root.img" 2>/dev/null || true)
        if [[ -f $ROOT/build/rootfs.uuid && -r $ROOT/build/rootfs.uuid ]]; then
            recorded_uuid=$(<"$ROOT/build/rootfs.uuid")
        fi
        if [[ -n $image_uuid && $image_uuid == "$recorded_uuid" ]]; then
            printf '[ready]   %-20s %s\n' 'UFS UUID match' "$image_uuid"
        elif [[ -n $image_uuid && -z $recorded_uuid ]]; then
            printf '[info]    %-20s %s (record file missing)\n' 'UFS image UUID' "$image_uuid"
        else
            printf '[warning] %-20s image=%s record=%s\n' 'UFS UUID mismatch' "${image_uuid:-missing}" "${recorded_uuid:-missing}"
            missing=1
        fi
    fi

    return "$missing"
}

check() {
    local missing=0 tool path cross medium=${1:-all}
    cross=$("${config[@]}" cross_compile)
    local -a tools=(bash python3 cpio gzip file blkid apt-get dpkg-deb flock)
    if [[ $medium == all || ! -d $ROOT/build/kernel/artifacts ]]; then
        tools+=(git tar make cpp dtc depmod bc bison flex "${cross}gcc")
    fi
    for tool in "${tools[@]}"; do
        if command -v "$tool" >/dev/null 2>&1; then
            printf '[ready]   tool                 %s\n' "$tool"
        else
            printf '[missing] tool                 %s\n' "$tool"
            missing=1
        fi
    done

    for path in \
        "$ROOT/scripts/prepare-busybox.sh" \
        "$ROOT/scripts/build-rootfs.sh" \
        "$ROOT/scripts/build-kernel.sh" \
        "$ROOT/scripts/build-initramfs.sh" \
        "$ROOT/rootfs/gs865-rootfs.sh" \
        "$ROOT/boot/init-"{sd,ufs}; do
        if [[ $medium != all && $path == "$ROOT/boot/init-"* && $path != "$ROOT/boot/init-$medium" ]]; then continue; fi
        if [[ -x $path ]]; then
            printf '[ready]   executable           %s\n' "${path#"$ROOT"/}"
        else
            printf '[missing] executable           %s\n' "${path#"$ROOT"/}"
            missing=1
        fi
    done

    need_file 'boot configuration' "$ROOT/boot/extlinux/extlinux.conf" || missing=1
    if [[ $medium != ufs ]] && ! python3 "$ROOT/scripts/sd-boot.py" check-tools; then
        echo '[missing] SD packaging tools: see docs/en/installation/sd.md (section 4.1)' >&2
        missing=1
    fi
    if [[ $medium != sd ]] && ! python3 "$ROOT/scripts/fastboot-ufs.py" check-tools; then
        echo '[missing] UFS packaging tools: see docs/en/installation/ufs.md (section 4.1)' >&2
        missing=1
    fi
    need_file 'kernel checker' "$ROOT/scripts/kernel_artifacts.py" || missing=1
    if [[ -r $ROOT/kernel/base-commit && -r $ROOT/kernel/base-tag && -r $ROOT/kernel/patches/series ]]; then
        printf '[ready]   kernel inputs        kernel/base-commit, base-tag, patches/series\n'
    else
        printf '[missing] kernel inputs        kernel/base-commit, base-tag, patches/series\n'
        missing=1
    fi

    return "$missing"
}

build_medium() {
    local medium=$1 mode=build path value key id
    shift
    local build=$ROOT/build kernel=$ROOT/build/kernel
    local packer=$ROOT/scripts/sd-boot.py image=$build/sd/root.img
    local -a outputs=("$build/initrd-init-$medium.gz")
    while (($#)); do
        case $1 in
            -h|--help)
                cat <<'EOF'
Usage: ./build.sh sd|ufs [OPTIONS]
  --region NAME  --suite NAME  --mirror URL  --security-mirror URL
  --image-size SIZE  --linux-repo URL_OR_PATH  --jobs N
  --dry-run       show the plan and settings without building
  --check-host    check tools for this medium without building

Build a fresh Server image set without writing a device. Existing kernel
artifacts are verified and reused. Move existing target outputs aside
first, or use the individual commands to finish an interrupted build.
EOF
                return 0 ;;
            --check-host|--dry-run)
                [[ $mode == build ]] || die 'choose only one preview or check mode'
                mode=$1 ;;
            --region|--suite|--mirror|--security-mirror|--image-size|--linux-repo|--jobs)
                (($# >= 2)) && [[ -n $2 && $2 != -* ]] || die "missing value for $1"
                # Share CLI overrides with the config reader in every stage.
                key=${1#--}
                key=${key^^}
                if [[ $key == JOBS ]]; then export JOBS="$2"
                else export "GS865_${key//-/_}=$2"; fi
                shift ;;
            *) die "unknown $medium build option: $1" ;;
        esac
        shift
    done
    if [[ $medium == sd ]]; then
        outputs+=("$image" "$build/sd/boot.fat32.img" "$build/sd/boot.fat32.img.sha256")
    else
        packer=$ROOT/scripts/fastboot-ufs.py
        image=$build/root.img
        outputs+=("$image" "$build/rootfs.uuid" "$build/fastboot")
    fi
    local -a rootfs=("$ROOT/scripts/build-rootfs.sh" --target "$medium")
    if [[ $mode == --dry-run ]]; then
        "${rootfs[@]}" --dry-run
        if [[ -e $kernel/artifacts ]]; then echo 'kernel=verify and reuse'; else echo 'kernel=build'; fi
        printf 'steps: check -> kernel -> busybox -> rootfs -> initramfs -> %s pack -> verify\n' "${packer##*/}"
        printf 'requires unused output: %s\n' "${outputs[@]}"
        return 0
    fi
    if [[ $mode == --check-host ]]; then
        check "$medium"
        "${rootfs[@]}" --check-host
        return 0
    fi

    # The kernel, BusyBox and APT caches are shared by both media.
    exec 9<"$ROOT"
    flock -n 9 || die 'another full build is running in this checkout'
    [[ ! -L $build && ! -L $kernel && ! -L $kernel/artifacts ]] || die 'symlinked build or kernel path'
    if [[ $medium == sd ]]; then
        [[ ! -L $build/sd && ( ! -e $build/sd || -d $build/sd ) ]] || die 'invalid build/sd directory'
    else
        [[ ! -v GS865_ROOTFS_UUID && ! -v GS865_ROOT_PARTUUID ]] || die 'unset root UUID overrides for a new UFS build'
    fi
    for path in "${outputs[@]}"; do
        [[ ! -e $path && ! -L $path ]] || die "output exists: $path; save the set or continue with individual commands"
    done
    check "$medium"
    "${rootfs[@]}" --check-host
    if [[ -e $kernel/artifacts ]]; then
        if [[ -e $kernel/.gs865-managed ]]; then
            value=$(python3 "$ROOT/scripts/kernel_artifacts.py" source-key)
            [[ -f $kernel/.kernel-inputs && $(<"$kernel/.kernel-inputs") == "$value" ]] ||
                die 'kernel inputs changed; review and rebuild the kernel separately'
        fi
        echo 'Reusing kernel artifacts:'
    else
        "$ROOT/scripts/build-kernel.sh"
    fi
    python3 "$ROOT/scripts/kernel_artifacts.py" verify
    "$ROOT/scripts/prepare-busybox.sh"
    "${rootfs[@]}"
    if [[ $medium == ufs ]]; then
        id=$(blkid -p -s UUID -o value "$image")
        [[ -n $id && -f $build/rootfs.uuid && ! -L $build/rootfs.uuid && $(<"$build/rootfs.uuid") == "$id" ]] ||
            die 'UFS filesystem and rootfs.uuid differ'
    else
        # The standalone SD packer intentionally needs no root image.
        value=$(debugfs -R 'cat /etc/gs865-kernel.sha256' "$image")
        [[ $(sha256sum < "$kernel/artifacts/SHA256SUMS") == "$value  -" ]] || die 'SD kernel and root image differ'
    fi
    "$ROOT/scripts/build-initramfs.sh" --init "init-$medium"
    python3 "$packer" pack
    python3 "$packer" verify
    printf 'Server build complete: %s. No device written.\n' "$medium"
}

run_kernel() {
    [[ -x $ROOT/scripts/build-kernel.sh ]] || die 'scripts/build-kernel.sh is missing or not executable'
    exec "$ROOT/scripts/build-kernel.sh" "$@"
}

run_initramfs() {
    local target=
    local -a forwarded=()
    while (($#)); do
        case $1 in
            --target)
                (($# >= 2)) || die '--target needs sd or ufs'
                target=$2
                shift 2
                ;;
            --target=*)
                target=${1#*=}
                shift
                ;;
            --init|-i)
                die 'use --target sd or --target ufs with build.sh'
                ;;
            --help|-h)
                cat <<'EOF'
Usage: ./build.sh initramfs --target sd|ufs [--force]
EOF
                return 0
                ;;
            *)
                forwarded+=("$1")
                shift
                ;;
        esac
    done
    [[ ${target:-} == sd || ${target:-} == ufs ]] || die 'initramfs requires --target sd or --target ufs'
    [[ -x $ROOT/scripts/build-initramfs.sh ]] || die 'scripts/build-initramfs.sh is missing or not executable'
    exec "$ROOT/scripts/build-initramfs.sh" --init "init-$target" "${forwarded[@]}"
}

[[ $# -gt 0 ]] || { usage; exit 2; }
command=$1
shift
if [[ -e $ROOT/build/upstream-linux || -L $ROOT/build/upstream-linux ||
      ( -d $ROOT/build/kernel/linux && ! -f $ROOT/build/kernel/.gs865-managed ) ||
      ( -d $ROOT/build/kernel/artifacts && ! -f $ROOT/build/kernel/artifacts/kernel.release ) ]]; then
    echo 'Legacy build/ detected. Unmount images and back up root.img, rootfs.uuid and any needed files. Clear build/ manually before rebuilding; no migration is performed.' >&2
    case $command in
        check|status|config|verify-kernel|help|--help|-h) ;;
        rootfs) ;; # The image builder handles legacy checks after parsing options.
        *) [[ ${1-} == --help || ${1-} == -h ]] || exit 2 ;;
    esac
fi
case $command in
    sd|ufs) build_medium "$command" "$@" ;;
    config) exec "${config[@]}" "$@" ;;
    verify-kernel) exec python3 "$ROOT/scripts/kernel_artifacts.py" verify "$@" ;;
    fetch)
        [[ $# == 0 || ( $# == 1 && $1 == --offline ) ]] || die 'fetch accepts only --offline'
        "$ROOT/scripts/build-kernel.sh" --fetch-only "$@"
        exec "$ROOT/scripts/prepare-busybox.sh" "$@"
        ;;
    busybox) exec "$ROOT/scripts/prepare-busybox.sh" "$@" ;;
    check)
        (($# == 0)) || die 'check does not accept positional arguments'
        check
        ;;
    status)
        (($# == 0)) || die 'status does not accept positional arguments'
        status
        ;;
    kernel)
        run_kernel "$@"
        ;;
    initramfs)
        run_initramfs "$@"
        ;;
    sd-boot) exec python3 "$ROOT/scripts/sd-boot.py" "$@" ;;
    rootfs)
        exec "$ROOT/scripts/build-rootfs.sh" "$@"
        ;;
    help|-h|--help)
        usage
        ;;
    *)
        printf 'Unknown command: %s\n\n' "$command" >&2
        usage >&2
        exit 2
        ;;
esac
