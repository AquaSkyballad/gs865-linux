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
  check                         check build tools, UFS packaging tools and repository inputs
  status                        show available cached sources and artifacts
  config [KEY ...]              show effective settings, or selected values
  fetch [--offline]             cache pinned Linux sources and prepare BusyBox
  busybox [--offline]           reuse or download Debian busybox-static:arm64
  kernel [OPTIONS]              run scripts/build-kernel.sh
  verify-kernel [DIR]           verify kernel artifacts and print their release
  initramfs --target NAME [OPTIONS]
                                build init-sd or init-ufs
  rootfs --target sd|ufs [OPTIONS]
                                build a host-side Debian root.img only

Settings: build.conf and sources.conf; optional overrides in local.conf.
Only fetch, kernel and busybox support --offline. Use the standalone rootfs
script for device installation. Back up images before clearing legacy build/.

Examples:
  ./build.sh check
  ./build.sh status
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
    local missing=0 tool path cross
    cross=$("${config[@]}" cross_compile)
    local -a tools=(bash git tar make cpp dtc depmod python3 cpio gzip file blkid apt-get dpkg-deb "${cross}gcc")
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
        "$ROOT/boot/init-sd" \
        "$ROOT/boot/init-ufs"; do
        if [[ -x $path ]]; then
            printf '[ready]   executable           %s\n' "${path#"$ROOT"/}"
        else
            printf '[missing] executable           %s\n' "${path#"$ROOT"/}"
            missing=1
        fi
    done

    # Use the packer's own dependency list without opening images or a device.
    if ! python3 "$ROOT/scripts/fastboot-ufs.py" check-tools; then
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
