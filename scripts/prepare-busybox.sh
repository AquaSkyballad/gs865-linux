#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
offline=0
opts=()
while (($#)); do
    case $1 in
        --offline) offline=1; shift ;;
        --region|--suite|--mirror) opts+=("$1" "${2:?missing value}"); shift 2 ;;
        -h|--help) echo 'Usage: prepare-busybox.sh [--offline] [--region NAME] [--suite SUITE] [--mirror URL]'; exit ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done
values=$(python3 "$root/scripts/build-config.py" "${opts[@]}" suite mirror)
mapfile -t cfg <<< "$values"
suite=${cfg[0]}; mirror=${cfg[1]}
build=$root/build
if [[ -e $build/upstream-linux || -L $build/upstream-linux || ( -d $build/kernel/linux && ! -f $build/kernel/.gs865-managed ) || ( -d $build/kernel/artifacts && ! -f $build/kernel/artifacts/kernel.release ) ]]; then
    echo 'Legacy build/ detected. Back up images and UUIDs, unmount and clear build/ manually.' >&2
    exit 2
fi
output=$build/busybox-aarch64
cache=$build/cache/busybox/$suite
valid() {
    local desc
    [[ -f $1 && -x $1 ]] || return 1
    desc=$(LC_ALL=C file -Lb -- "$1") || return 1
    [[ $desc == *'ARM aarch64'* && ( $desc == *'statically linked'* || $desc == *'static-pie linked'* ) ]]
}
if [[ -e $output || -L $output ]]; then
    valid "$output" || { echo "Invalid existing BusyBox: $output" >&2; exit 1; }
    echo "Using existing $output"
    exit 0
fi
[[ $(realpath -m -- "$cache") == "$cache" ]] || { echo 'Refusing a symlinked BusyBox cache' >&2; exit 1; }
if [[ ! -f $cache/package.deb ]]; then
    (( ! offline )) || { echo 'BusyBox cache miss in offline mode' >&2; exit 1; }
    key=/usr/share/keyrings/debian-archive-keyring.gpg
    [[ -s $key ]] || key=/usr/share/keyrings/debian-archive-keyring.pgp
    [[ -s $key ]] || { echo 'Install debian-archive-keyring' >&2; exit 1; }
    [[ ! -e $cache ]] || { echo "Incomplete BusyBox cache: $cache" >&2; exit 1; }
    mkdir -p -- "${cache%/*}"
    tmp=$(mktemp -d "${cache%/*}/.download.XXXXXXXX")
    trap 'rm -rf -- "$tmp"' EXIT
    # Use private arm64 indexes; do not register a foreign architecture on the host.
    (
        cd "$tmp"
        mkdir -p lists/partial result
        printf 'deb [arch=arm64 signed-by=%s] %s %s main\n' "$key" "$mirror" "$suite" > debian.list
        apt=(apt-get -o APT::Architecture=arm64 -o Dir::Etc::sourcelist="$tmp/debian.list"
             -o Dir::Etc::sourceparts=- -o Dir::State::lists="$tmp/lists"
             -o Dir::State::status=/dev/null -o Dir::Cache::pkgcache= -o Dir::Cache::srcpkgcache=)
        "${apt[@]}" update --error-on=any
        "${apt[@]}" download busybox-static:arm64
        mv -- busybox-static_*_arm64.deb result/package.deb
        cd result
        sha256sum package.deb > SHA256SUMS
    )
    mv -nT -- "$tmp/result" "$cache"
    [[ ! -e $tmp/result ]] || { echo "BusyBox cache already exists: $cache" >&2; exit 1; }
    rm -rf -- "$tmp"
    trap - EXIT
fi
pkg=$cache/package.deb
[[ -f $cache/SHA256SUMS && ! -L $pkg && ! -L $cache/SHA256SUMS ]] || { echo 'Invalid BusyBox cache' >&2; exit 1; }
[[ $(cd "$cache" && sha256sum package.deb) == "$(<"$cache/SHA256SUMS")" ]] || { echo 'BusyBox checksum mismatch' >&2; exit 1; }
[[ $(dpkg-deb -f "$pkg" Package) == busybox-static && $(dpkg-deb -f "$pkg" Architecture) == arm64 ]] || { echo 'Expected busybox-static:arm64' >&2; exit 1; }
tmp=$(mktemp -d "$build/.busybox.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
dpkg-deb -x "$pkg" "$tmp"
for bin in "$tmp/usr/bin/busybox" "$tmp/bin/busybox"; do
    if valid "$bin"; then
        install -m 755 "$bin" "$tmp/ready"
        ln -T "$tmp/ready" "$output"
        echo "BusyBox: $output"
        exit 0
    fi
done
echo 'Missing static arm64 BusyBox in cached package' >&2
exit 1
