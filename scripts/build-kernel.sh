#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if (( $# != 2 )); then
    echo "Usage: $0 <upstream-linux-git-repo> <new-build-directory>" >&2
    exit 2
fi
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
base=$(<"$root/kernel/base-commit")
upstream=$(realpath -e -- "$1")
work=$(realpath -m -- "$2")
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
jobs=${JOBS:-$(nproc)}

for tool in git tar make cpp dtc python3 "${cross}gcc"; do
    command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done
git -C "$upstream" cat-file -e "$base^{commit}"
# Refuse existing paths so retries never overwrite an earlier build.
mkdir -- "$work"
mkdir -- "$work/linux" "$work/build" "$work/artifacts"

# Export the pinned commit, not the caller's working tree or index.
git -C "$upstream" archive "$base" | tar -xf - -C "$work/linux"
src=$work/linux
out=$work/build
artifacts=$work/artifacts
# Treat the exported source as standalone, even inside a larger Git checkout.
export GIT_CEILING_DIRECTORIES="$work"
while IFS= read -r patch; do
    git -C "$src" apply --whitespace=error "$root/kernel/patches/$patch"
done < "$root/kernel/patches/series"

kmake=(make -C "$src" "O=$out" ARCH=arm64 "CROSS_COMPILE=$cross" LOCALVERSION=-gs865)
fragments=("$root/kernel/config/base.config" "$root/kernel/config/drivers.config")
"${kmake[@]}" defconfig
"$src/scripts/kconfig/merge_config.sh" -m -O "$out" "$out/.config" "${fragments[@]}"
"${kmake[@]}" olddefconfig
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
