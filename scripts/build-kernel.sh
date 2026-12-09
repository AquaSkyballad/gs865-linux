#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

# All inputs and outputs stay inside the repository: build/ is git-ignored.
#   upstream git repo  (default: build/upstream-linux, shallow clone on first run)
#   build directory    (default: build/kernel, must not exist yet)
#
# A clean build exports the pinned commit, applies the patches and merges the
# configuration. An incremental build reuses that tree as-is and only runs make,
# which is what you want while iterating on files already in build/kernel/linux.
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
      --clean-all     also delete the upstream clone (next build re-downloads it).
  -h, --help          this text

Paths are fixed: build/upstream-linux holds the shallow clone, build/kernel the
exported sources, objects and artifacts. To keep either of them somewhere else,
replace the path with a symlink; the script follows it. Delete only the build
directory when you change patches or configuration, and only the upstream clone
when you change kernel/base-tag or kernel/base-commit.
EOF
}

incremental=0
clean=0
clean_all=0
only_clean=0
while (( $# )); do
    case "$1" in
        -i|--incremental) incremental=1; shift ;;
        -r|--rebuild) clean=1; shift ;;
        -c|--clean) clean=1; only_clean=1; shift ;;
        --clean-all) clean=1; clean_all=1; only_clean=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
        *) echo "Unexpected argument: $1 (paths are fixed, use a symlink)" >&2
           usage; exit 2 ;;
    esac
done
if (( $# )); then
    echo "Unexpected argument: $1 (paths are fixed, use a symlink)" >&2
    usage
    exit 2
fi

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
base=$(<"$root/kernel/base-commit")
upstream_link=$root/build/upstream-linux
work_link=$root/build/kernel
upstream=$(realpath -m -- "$upstream_link")
work=$(realpath -m -- "$work_link")
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
jobs=${JOBS:-$(nproc)}

for tool in git tar make cpp dtc python3 "${cross}gcc"; do
    command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done

wipe() {
    local path=$1 what=$2
    [ -n "$path" ] || { echo "Refusing to remove an empty path" >&2; exit 2; }
    case "$path" in
        /|.|..) echo "Refusing to remove $path" >&2; exit 2 ;;
    esac
    if [ -e "$path" ]; then
        echo "Removing $what: $path" >&2
        rm -rf -- "$path"
    else
        echo "Nothing to remove: $path" >&2
    fi
    # If the canonical path came from a symlink, remove the dangling link too.
    local link=${3:-}
    if [ -n "$link" ] && [ -L "$link" ] && [ ! -e "$link" ]; then
        echo "Removing symlink: $link" >&2
        rm -f -- "$link"
    fi
}

if (( clean_all )); then
    wipe "$work" "build directory" "$work_link"
    wipe "$upstream" "upstream clone" "$upstream_link"
    printf '%s\n' "Cleaned. The next build re-clones the pinned tag."
    exit 0
fi
if (( clean )) && (( only_clean )); then
    wipe "$work" "build directory" "$work_link"
    printf '%s\n' "Cleaned. Run the script again to build."
    exit 0
fi
if (( clean )); then
    wipe "$work" "build directory" "$work_link"
fi

if (( incremental == 0 )) && [ -e "$work" ]; then
    echo "Build directory already exists: $work" >&2
    echo "Use --incremental to rebuild in place, or delete it for a clean build." >&2
    exit 2
fi
if (( incremental == 1 )) && [ ! -d "$work/linux" ]; then
    echo "Nothing to reuse: $work/linux is missing. Run a clean build first." >&2
    exit 2
fi

if [ ! -d "$upstream" ]; then
    # kernel.org does not support partial-clone filters, so a filtered clone silently
    # becomes a full ~5 GB one. Pin the tag and take a single-commit shallow clone.
    tag=$(<"$root/kernel/base-tag")
    echo "Cloning $tag (shallow) into $upstream" >&2
    mkdir -p -- "$(dirname -- "$upstream")"
    git clone --bare --depth 1 --branch "$tag" \
        https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git "$upstream"
fi
if ! git -C "$upstream" cat-file -e "$base^{commit}"; then
    echo "$upstream does not contain $base (kernel/base-commit)." >&2
    echo "Fetch it, or point the first argument at another kernel repository." >&2
    exit 2
fi

fragments=("$root/kernel/config/base.config" "$root/kernel/config/drivers.config")
kmake=(make -C "$work/linux" "O=$work/build" ARCH=arm64 "CROSS_COMPILE=$cross" LOCALVERSION=-gs865)

if (( incremental == 0 )); then
    # Refuse existing paths so retries never overwrite an earlier build.
    mkdir -- "$work"
    mkdir -- "$work/linux" "$work/build" "$work/artifacts"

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
else
    echo "Incremental build: reusing the sources and configuration already in $work" >&2
fi

src=$work/linux
out=$work/build
artifacts=$work/artifacts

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
printf '%s\n' "Artifacts: $artifacts"
