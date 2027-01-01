#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Pack or check the GS865 SD FAT32 boot partition, never a whole card."""

import argparse
import gzip
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
import kernel_artifacts


ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build'
SD = BUILD / 'sd'
IMAGE = SD / 'boot.fat32.img'
SUM = SD / (IMAGE.name + '.sha256')
SIZE = 1024 ** 3
SECTOR = 512
CLUSTER = 4096
START = 2048
LABEL = 'GS865BOOT'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def regular(path):
    require(not path.is_symlink() and path.is_file() and path.stat().st_size,
            f'Expected a nonempty regular file: {path}')
    return path


def inputs():
    kernel = BUILD / 'kernel/artifacts'
    kernel_artifacts.verify(kernel)
    initrd = regular(BUILD / 'initrd-init-sd.gz')
    init = subprocess.check_output(['cpio', '-i', '--quiet', '--to-stdout', 'init'],
                                   input=gzip.decompress(initrd.read_bytes()))
    require(init == (ROOT / 'boot/init-sd').read_bytes(),
            'Wrong /init; run ./build.sh initramfs --target sd --force')
    return {'Image': regular(kernel / 'Image'),
            'gs865.dtb': regular(kernel / 'gs865.dtb'),
            'initrd.gz': initrd,
            'extlinux/extlinux.conf': regular(ROOT / 'boot/extlinux/extlinux.conf')}


def checksum(image):
    return f'{kernel_artifacts.digest(image)}  {IMAGE.name}\n'


def verify(image, files):
    require(regular(image).stat().st_size == SIZE, 'Expected a 1 GiB partition image')
    with image.open('rb') as f:
        bpb = f.read(SECTOR)
    require(bpb[82:90] == b'FAT32   ' and bpb[71:82].rstrip() == LABEL.encode('ascii')
            and struct.unpack_from('<HB', bpb, 11) == (SECTOR, CLUSTER // SECTOR)
            and struct.unpack_from('<II', bpb, 28) == (START, SIZE // SECTOR),
            'Wrong FAT32 label, sector size, cluster size or partition geometry')
    subprocess.run(['fsck.fat', '-n', image], check=True)
    for name, source in files.items():
        path = '::/' + name
        # A valid FAT can still have fragmented files that OpenABL fails to load.
        chain = subprocess.check_output(['mshowfat', '-i', image, path], text=True).strip()
        match = re.fullmatch(r'[^<]*<(\d+)(?:-(\d+))?>', chain)
        require(match, f'Fragmented or invalid cluster chain: {name}')
        first, last = match.groups()
        count = (source.stat().st_size + CLUSTER - 1) // CLUSTER
        require(int(last or first) - int(first) + 1 == count, f'Wrong chain length: {name}')
        data = subprocess.check_output(['mcopy', '-i', image, path, '-'])
        require(data == source.read_bytes(), f'FAT readback differs from input: {name}')
        print(f'OK: {chain}')


def pack():
    for path in (IMAGE, SUM):
        require(not os.path.lexists(path), f'Output exists; back up and move it first: {path}')
    files = inputs()
    SD.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=SD) as tmp:
        image = Path(tmp) / IMAGE.name
        stamp = Path(tmp) / SUM.name
        with image.open('xb') as f:
            f.truncate(SIZE)
        subprocess.run(['mkfs.fat', '-F', '32', '-S', str(SECTOR), '-s', str(CLUSTER // SECTOR),
                        # Avoid rounding the volume down to a partial track.
                        '-g', '64/32', '-h', str(START), '-n', LABEL, image], check=True)
        for name, source in files.items():
            if '/' in name:
                subprocess.run(['mmd', '-i', image, '::/extlinux'], check=True)
            subprocess.run(['mcopy', '-i', image, source, '::/' + name], check=True)
        verify(image, files)
        stamp.write_text(checksum(image), encoding='ascii')
        # Hard links publish complete files without replacing a concurrent build.
        os.link(image, IMAGE)
        try:
            os.link(stamp, SUM)
        except OSError:
            if IMAGE.samefile(image):
                IMAGE.unlink()
            raise
    print(f'Created {IMAGE} and {SUM.name}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['check-tools', 'pack', 'verify'])
    args = parser.parse_args()
    tools = ['fsck.fat', 'mcopy', 'mshowfat', 'cpio']
    if args.action != 'verify':
        tools += ['mkfs.fat', 'mmd']
    missing = [tool for tool in tools if not shutil.which(tool)]
    require(not missing, 'Missing tools: ' + ', '.join(missing))
    if args.action == 'check-tools':
        print('[ready]   SD packaging tools   ' + ' '.join(tools))
        return
    require(not BUILD.is_symlink() and not SD.is_symlink(), 'Refusing symlinked build or SD directory')
    if args.action == 'pack':
        pack()
    else:
        require(regular(SUM).read_text(encoding='ascii') == checksum(regular(IMAGE)),
                'SD boot image SHA256 mismatch')
        verify(IMAGE, inputs())
        print('SD boot partition OK')


if __name__ == '__main__':
    os.environ['LC_ALL'] = 'C'
    os.umask(0o077)
    try:
        main()
    except (OSError, ValueError, EOFError, struct.error, subprocess.SubprocessError) as error:
        sys.exit(f'Error: {error}')
