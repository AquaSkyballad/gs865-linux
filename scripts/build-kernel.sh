#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage: build-kernel.sh [options]

  -i, --incremental   reuse the existing build directory: no re-export, no patch,
                      no config merge. Patches and configuration edits need a
                      clean build to take effect.
  -r, --rebuild       delete the build directory, then do a clean build
                      (the upstream clone is kept, so no re-download).
  -c, --clean         delete the build directory and exit; the upstream clone and
                      the git repository stay untouched.
      --clean-all     remove the kernel build and managed Linux cache only
      --fetch-only    prepare the pinned Linux commit without compiling
      --offline       do not download missing sources
      --linux-repo R  use a mirror URL or a read-only local repository
      --jobs N        number of parallel jobs
  -h, --help          this text

Sources: build/cache/linux.git or an external local repository.
Work and artifacts: build/kernel. Clean refuses symlinks and unmanaged paths.
EOF
}

offline=0
fetch_only=0
incremental=0
rebuild=0
clean=0
clean_all=0
only_clean=0
while (( $# )); do
    case "$1" in
        --offline) offline=1; shift ;;
        --fetch-only) fetch_only=1; shift ;;
        --linux-repo) export GS865_LINUX_REPO="${2:?missing repository}"; shift 2 ;;
        --jobs) export JOBS="${2:?missing job count}"; shift 2 ;;
        -i|--incremental) incremental=1; shift ;;
        -r|--rebuild) clean=1; rebuild=1; shift ;;
        -c|--clean) clean=1; only_clean=1; shift ;;
        --clean-all) clean=1; clean_all=1; only_clean=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
        *) echo "Unexpected argument: $1" >&2
           usage; exit 2 ;;
    esac
done
if (( $# )); then
    echo "Unexpected argument: $1" >&2
    usage
    exit 2
fi

die() { echo "Error: $*" >&2; exit 2; }
(( incremental + only_clean + rebuild + fetch_only <= 1 )) || die 'conflicting kernel operations'
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
build=$root/build
work=$build/kernel
cache=$build/cache/linux.git
base=$(<"$root/kernel/base-commit")
tag=$(<"$root/kernel/base-tag")
[[ $base =~ ^[0-9a-f]{40}$ ]] || die 'invalid pinned commit'
values=$(python3 "$root/scripts/build-config.py" linux_repo jobs cross_compile)
mapfile -t cfg <<< "$values"
repo=${cfg[0]}; jobs=${cfg[1]}; cross=${cfg[2]}
if [[ $jobs == auto ]]; then jobs=$(nproc); fi
[[ ! -L $build && ! -L $build/cache && ! -L $work && ! -L $cache ]] || die 'refusing symlinked build/cache paths'
if [[ -e $build/upstream-linux || -L $build/upstream-linux || ( -d $work/linux && ! -f $work/.gs865-managed ) || ( -d $work/artifacts && ! -f $work/artifacts/kernel.release ) ]]; then
    die 'Legacy build/ detected. Unmount images, back up files and UUIDs, then clear build/ manually. No automatic migration.'
fi

if [[ $repo == /* || $repo == file:///* ]]; then
    local_path=$(realpath -m -- "${repo#file://}")
    [[ $local_path != "$work" && $local_path != "$work/"* && $local_path != "$cache" && $local_path != "$cache/"* ]] || die 'local repository overlaps managed paths'
fi

# Only remove directories created here. Check both before deleting either.
managed() {
    local dir=$1
    [[ ! -e $dir ]] && return 0
    [[ -d $dir && -f $dir/.gs865-managed && ! -L $dir/.gs865-managed ]] || die "unmanaged: $dir"
    local mounts mp
    mounts=$(findmnt -n -o TARGET --list) || die 'cannot check mount points'
    while IFS= read -r mp; do
        [[ $mp != "$dir" && $mp != "$dir/"* ]] || die "mounted: $mp"
    done <<< "$mounts"
}
if (( clean )); then
    managed "$work"
    if (( clean_all )); then managed "$cache"; fi
    if (( only_clean )); then
        rm -rf -- "$work"
        if (( clean_all )); then rm -rf -- "$cache"; fi
        exit 0
    fi
fi
if (( !fetch_only && !incremental && !clean )) && [[ -e $work ]]; then
    die 'Build directory already exists; use --incremental or --rebuild'
fi
checker=$root/scripts/kernel_artifacts.py
inputs=$(python3 "$checker" source-key)
if (( incremental )); then
    [[ -d $work/linux && -f $work/build/.config ]] || die 'missing configured kernel tree'
    [[ $(<"$work/.gs865-managed") == "$base" ]] || die 'kernel commit changed; use --rebuild'
    [[ -f $work/.kernel-inputs && $(<"$work/.kernel-inputs") == "$inputs" ]] || die 'patches or configuration changed; use --rebuild'
else
    export GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1
    if [[ $repo == /* || $repo == file:///* ]]; then
        upstream=$local_path
        [[ -d $upstream && ( -e $upstream/.git || -f $upstream/HEAD ) ]] || die 'missing local Linux repository'
    else
        upstream=$cache
        managed "$cache"
        if [[ -d $cache ]]; then
            [[ $(git --git-dir="$cache" rev-parse --is-bare-repository) == true ]] || die 'invalid Linux cache'
        fi
        if [[ ! -d $cache ]] || ! git --git-dir="$cache" cat-file -e "$base^{commit}" 2>/dev/null; then
            (( !offline )) || die "Linux cache miss: $base (offline)"
            if [[ ! -e $cache ]]; then
                mkdir -p "$build/cache"
                git init --bare -q "$cache"
                touch "$cache/.gs865-managed"
            fi
            git --git-dir="$cache" fetch --no-tags --no-recurse-submodules --depth 1 "$repo" "refs/tags/$tag"
            [[ $(git --git-dir="$cache" rev-parse 'FETCH_HEAD^{commit}') == "$base" ]] || die 'tag differs from pinned commit'
            git --git-dir="$cache" update-ref "refs/gs865/$base" "$base"
        fi
    fi
    git -C "$upstream" cat-file -e "$base^{commit}" || die "missing Linux commit: $base"
    echo "Linux $tag ($base): $upstream"
    if (( fetch_only )); then exit 0; fi
fi
for tool in git tar make cpp dtc depmod python3 "${cross}gcc"; do
    command -v "$tool" >/dev/null || die "missing tool: $tool"
done
mkdir -p "$build"
if (( clean )); then rm -rf -- "$work"; fi

fragments=("$root/kernel/config/base.config" "$root/kernel/config/drivers.config")
kmake=(make -C "$work/linux" "O=$work/build" ARCH=arm64 "CROSS_COMPILE=$cross" LOCALVERSION=-gs865)

if (( incremental == 0 )); then
    # Refuse existing paths so retries never overwrite an earlier build.
    mkdir -- "$work"
    printf '%s\n' "$base" > "$work/.gs865-managed"
    mkdir -- "$work/linux" "$work/build"

    # Export the pinned commit, not the caller's working tree or index.
    git -C "$upstream" archive "$base" | tar -xf - -C "$work/linux"
    # Treat the exported source as standalone, even inside a larger Git checkout.
    export GIT_CEILING_DIRECTORIES="$work"
    while IFS= read -r patch; do
        git -C "$work/linux" apply --whitespace=error "$root/kernel/patches/$patch"
    done < "$root/kernel/patches/series"

    "${kmake[@]}" defconfig
    "$work/linux/scripts/kconfig/merge_config.sh" -m -O "$work/build" \
        "$work/build/.config" "${fragments[@]}"
    "${kmake[@]}" olddefconfig
    printf '%s\n' "$inputs" > "$work/.kernel-inputs"
else
    echo "Incremental build: reusing the sources and configuration already in $work" >&2
fi

src=$work/linux
out=$work/build
# Stage all outputs together. A failed incremental build must not mix releases.
[[ ! -L $work/artifacts && ! -e $work/.previous && ! -L $work/.previous ]] || die 'check artifacts and .previous before rebuilding'
artifacts=$(mktemp -d "$work/.artifacts.XXXXXXXX")
trap 'rm -rf -- "$artifacts"' EXIT

python3 - "$out/.config" "${fragments[@]}" <<'PY'
import sys
from pathlib import Path


def read_config(path):
    values = {}
    for line in Path(path).read_text().splitlines():
        if line.startswith('CONFIG_') and '=' in line:
            key, value = line.split('=', 1)
            values[key] = value
        elif line.startswith('# CONFIG_') and line.endswith(' is not set'):
            values[line.removeprefix('# ').removesuffix(' is not set')] = 'n'
    return values


actual = read_config(sys.argv[1])
requested = {}
for path in sys.argv[2:]:
    requested.update(read_config(path))
errors = [f'{key}: requested {value}, got {actual.get(key, "n")}'
          for key, value in requested.items() if actual.get(key, 'n') != value]
if errors:
    sys.exit('\n'.join(errors))
PY

qcom=$src/arch/arm64/boot/dts/qcom
{
    printf '#include "qrb5165-rb5.dts"\n'
    cat "$root/board/gs865.dtsi"
} | cpp -P -nostdinc -undef -x assembler-with-cpp \
    -I "$src/include" -I "$qcom" - -o "$out/gs865.dts"
dtc -I dts -O dtb -o "$artifacts/gs865.dtb" "$out/gs865.dts"

"${kmake[@]}" -j"$jobs" Image modules
"${kmake[@]}" INSTALL_MOD_PATH="$artifacts/modules" INSTALL_MOD_STRIP=1 modules_install
cp -- "$out/arch/arm64/boot/Image" "$artifacts/Image"
cp -- "$out/include/config/kernel.release" "$artifacts/kernel.release"
release=$(<"$artifacts/kernel.release")
[[ $release =~ ^[0-9][A-Za-z0-9._+-]{0,63}$ ]] || die 'invalid kernel release'
for link in "$artifacts/modules/lib/modules/$release/"{build,source}; do
    if [[ -L $link ]]; then unlink -- "$link"; fi
done
python3 "$checker" create "$artifacts"
chmod 755 "$artifacts"
if [[ -d $work/artifacts ]]; then mv -T -- "$work/artifacts" "$work/.previous"; fi
if ! mv -T -- "$artifacts" "$work/artifacts"; then
    if [[ -d $work/.previous ]]; then mv -T -- "$work/.previous" "$work/artifacts"; fi
    die 'cannot publish kernel artifacts'
fi
trap - EXIT
rm -rf -- "$work/.previous"
printf '%s\n' "Artifacts: $work/artifacts"
