#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Build or verify a portable GS865 kernel directory without the Linux tree."""
import argparse
import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
DEFAULT = ROOT / 'build/kernel/artifacts'
SUMS = 'SHA256SUMS'


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def source_key():
    # These inputs are applied only when exporting and configuring a fresh tree.
    series = ROOT / 'kernel/patches/series'
    inputs = [ROOT / 'kernel/base-commit', ROOT / 'kernel/config/base.config',
              ROOT / 'kernel/config/drivers.config', series]
    inputs.extend(series.parent / name for name in series.read_text().splitlines())
    return hashlib.sha256(''.join(digest(p) for p in inputs).encode()).hexdigest()


def release(folder):
    path = folder / 'kernel.release'
    require(not path.is_symlink() and path.is_file(), f'Missing or unsafe {path}')
    value = path.read_text(encoding='ascii')
    require(re.fullmatch(r'[0-9][A-Za-z0-9._+-]{0,63}\n', value), 'Invalid kernel.release')
    return value.rstrip()


def files(folder):
    for path in sorted(folder.iterdir()):
        require(not path.is_symlink(), f'Symlink in kernel artifacts: {path}')
        if path.is_dir():
            yield from files(path)
        else:
            require(path.is_file(), f'Not a regular file: {path}')
            yield path


def checksums(folder):
    require(folder.is_dir() and not folder.is_symlink(), f'Invalid artifact directory: {folder}')
    # Enumerate the actual tree, not paths supplied by an untrusted checksum file.
    paths = list(files(folder))
    version = release(folder)
    modules = folder / 'modules/lib/modules'
    require(modules.is_dir() and list(modules.iterdir()) == [modules / version],
            f'Expected exactly one module tree for {version}')
    require((modules / version / 'modules.dep').stat().st_size, 'Empty modules.dep')
    require(any(p.name.endswith(('.ko', '.ko.gz', '.ko.xz', '.ko.zst')) for p in paths
                if modules / version / 'kernel' in p.parents), 'Missing kernel modules')
    with (folder / 'Image').open('rb') as image:
        require(image.read(60)[56:] == b'ARM\x64', 'Invalid arm64 Image')
    with (folder / 'gs865.dtb').open('rb') as dtb:
        require(dtb.read(4) == b'\xd0\x0d\xfe\xed', 'Invalid device tree')
    lines = []
    for path in paths:
        name = path.relative_to(folder).as_posix()
        require(name.isprintable() and '\\' not in name, f'Unsafe name: {name!r}')
        if name != SUMS:
            lines.append(f'{digest(path)}  {name}\n')
    return ''.join(lines)


def verify(folder):
    sums = checksums(folder)
    require((folder / SUMS).read_text(encoding='utf-8') == sums,
            'Kernel checksum or file list mismatch; restore the complete artifacts directory')
    return release(folder)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('create', 'verify', 'source-key'))
    parser.add_argument('folder', nargs='?', type=Path, default=DEFAULT)
    args = parser.parse_args()
    if args.action == 'source-key':
        print(source_key())
    elif args.action == 'create':
        sums = checksums(args.folder)
        with (args.folder / SUMS).open('x', encoding='utf-8') as stream:
            stream.write(sums)
    else:
        print(verify(args.folder))


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f'Kernel artifacts: {error}')
