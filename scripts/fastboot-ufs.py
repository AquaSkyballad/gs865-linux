#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Build and install a matched GS865 UFS image pair. See docs/en/installation/ufs.md."""

import argparse
import gzip
import hashlib
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import uuid


ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build'
BOOT = 'gs865-boot.img'
SPARSE = 'gs865-rootfs.sparse.img'
SUMS = 'SHA256SUMS'
MIB = 1024 * 1024
BOOT_SIZE = 128 * MIB
ANDROID_IMAGES = {'boot_a': 96 * MIB, 'boot_b': 96 * MIB,
                  'recovery_a': 100 * MIB, 'recovery_b': 100 * MIB}
BLOCK = 4096
CHUNK = 4 * MIB


def require(ok, message):
    if not ok:
        raise ValueError(message)


def regular(path):
    require(not path.is_symlink() and path.is_file() and path.stat().st_size,
            f'Expected a nonempty regular file: {path}')
    return path


def output(*args, data=None):
    return subprocess.check_output(args, input=data)


def digest(path):
    h = hashlib.sha256()
    with regular(path).open('rb') as f:
        for buf in iter(lambda: f.read(CHUNK), b''):
            h.update(buf)
    return h.hexdigest()


def checksums(folder):
    # Never use paths supplied by a checksum file.
    return ''.join(f'{digest(folder / name)}  {name}\n' for name in (BOOT, SPARSE))


def sparse_info(path, raw=None):
    """Check the full Android sparse stream without making a second raw image."""
    with path.open('rb') as f:
        magic, major, minor, hs, cs, block, blocks, count, crc = struct.unpack(
            '<I4H4I', f.read(28))
        require((magic, major, minor, hs, cs, block, crc) ==
                (0xed26ff3a, 1, 0, 28, 12, BLOCK, 0), 'Unexpected Android sparse header')
        size = blocks * block
        require(0 < size <= 256 * 1024 * MIB, 'Invalid expanded root size')
        if raw:
            require(size == raw.stat().st_size, 'Expanded size differs from root.img')
        h = hashlib.sha256()
        done = 0
        for _ in range(count):
            kind, _, length, total = struct.unpack('<HHII', f.read(12))
            left = length * block
            require(0 < left <= size - done, 'Bad sparse block count')
            # img2simg without -s encodes zeros as FILL. A skipped region could
            # retain unrelated data on the destination instead of writing zeros.
            require(kind in (0xcac1, 0xcac2), 'Expected only RAW and FILL chunks')
            fill = kind == 0xcac2
            require(total == 12 + (4 if fill else left), 'Bad sparse chunk size')
            if fill:
                pattern = f.read(4)
                require(len(pattern) == 4, 'Short FILL chunk')
                buf = pattern * (min(left, CHUNK) // 4)
            while left:
                n = min(left, CHUNK)
                data = buf[:n] if fill else f.read(n)
                require(len(data) == n, 'Short RAW chunk')
                if not done:
                    # The UFS init checks the ext magic, extents and UUID here.
                    require(data[1080:1082] == b'\x53\xef' and data[1120] & 0x40,
                            'Missing ext4 superblock or extents')
                    root_id = uuid.UUID(bytes=data[1128:1144])
                    require(root_id.int, 'Empty ext4 UUID')
                h.update(data)
                done += n
                left -= n
        require(done == size and not f.read(1), 'Incomplete or trailing sparse data')
    if raw:
        require(h.hexdigest() == digest(raw), 'Sparse round-trip SHA256 mismatch')
    print(f'Expanded root: {size} bytes, SHA256 {h.hexdigest()}')
    return str(root_id), size


def init_id(initrd):
    archive = gzip.decompress(initrd)
    def member(name):
        return output('cpio', '-i', '--quiet', '--to-stdout', name, data=archive)
    require(member('init') == (ROOT / 'boot/init-ufs').read_bytes(),
            'Wrong /init; rebuild the UFS initramfs with this checkout')
    return member('rootfs.uuid').decode('ascii').strip()


def fat_file(boot, name):
    return output('mcopy', '-i', boot, '::/' + name, '-')


def verify(folder, raw=None):
    expected = regular(folder / SUMS).read_text(encoding='ascii')
    require(expected == checksums(folder), 'Image checksums do not match SHA256SUMS')
    boot = folder / BOOT
    require(boot.stat().st_size == BOOT_SIZE, 'Expected a 128 MiB boot image')
    with boot.open('rb') as f:
        bpb = f.read(512)
    require(bpb[54:62] == b'FAT16   ' and struct.unpack_from('<H', bpb, 11)[0] == BLOCK,
            'Expected FAT16 with 4096-byte sectors')
    subprocess.run(['fsck.fat', '-n', boot], check=True)
    require(fat_file(boot, 'extlinux/extlinux.conf') ==
            (ROOT / 'boot/extlinux/extlinux.conf').read_bytes(), 'Wrong extlinux.conf')
    require(fat_file(boot, 'Image')[56:60] == b'ARM\x64', 'Not an arm64 Image')
    require(fat_file(boot, 'gs865.dtb')[:4] == b'\xd0\x0d\xfe\xed', 'Not a DTB')
    embedded = init_id(fat_file(boot, 'initrd.gz'))
    root_id, size = sparse_info(folder / SPARSE, raw)
    require(embedded == root_id, 'Boot and root filesystem UUIDs differ')
    print(f'Image pair OK: ext4 UUID {root_id}')
    return size


def pack(folder):
    require(not folder.exists() and not folder.is_symlink(),
            f'Output already exists: {folder}. Choose a new --images directory.')
    kernel = BUILD / 'kernel/artifacts'
    subprocess.run([sys.executable, ROOT / 'scripts/kernel_artifacts.py', 'verify', kernel], check=True)
    files = {'Image': regular(kernel / 'Image'),
             'initrd.gz': regular(BUILD / 'initrd-init-ufs.gz'),
             'gs865.dtb': regular(kernel / 'gs865.dtb'),
             'extlinux/extlinux.conf': regular(ROOT / 'boot/extlinux/extlinux.conf')}
    raw = regular(BUILD / 'root.img')
    require(not output('losetup', '-j', raw).strip(), 'Detach root.img before packing')
    stamp = output('debugfs', '-R', 'cat /etc/gs865-kernel.sha256', raw).strip()
    require(stamp == digest(kernel / SUMS).encode('ascii'),
            'Kernel artifacts differ from the modules installed in root.img; rebuild the root image')
    require(output('blkid', '-p', '-s', 'TYPE', '-o', 'value', raw).strip() == b'ext4',
            'Expected a raw ext4 build/root.img')
    root_id = output('blkid', '-p', '-s', 'UUID', '-o', 'value', raw).decode().strip()
    require(root_id and init_id(files['initrd.gz'].read_bytes()) == root_id,
            'UUID mismatch; run ./scripts/build-initramfs.sh -i init-ufs -f')
    fstab = output('debugfs', '-R', 'cat /etc/fstab', raw).decode()
    entries = [s.split() for s in fstab.splitlines() if s.strip() and not s.lstrip().startswith('#')]
    require([e[:3] for e in entries if e[1:2] == ['/']] == [['UUID=' + root_id, '/', 'ext4']],
            'Check the root UUID in /etc/fstab inside root.img')
    subprocess.run(['e2fsck', '-fn', raw], check=True)
    folder.parent.mkdir(parents=True, exist_ok=True)
    # Publish only a complete pair. Never overwrite an existing build.
    with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
        stage = Path(tmp) / 'pair'
        stage.mkdir()
        boot = stage / BOOT
        with boot.open('xb') as f:
            f.truncate(BOOT_SIZE)
        subprocess.run(['mkfs.fat', '-F', '16', '-S', str(BLOCK), '-n', 'GS865UF', boot], check=True)
        subprocess.run(['mmd', '-i', boot, '::/extlinux'], check=True)
        for name, src in files.items():
            subprocess.run(['mcopy', '-i', boot, src, '::/' + name], check=True)
            require(fat_file(boot, name) == src.read_bytes(), f'FAT readback failed: {name}')
        subprocess.run(['img2simg', raw, stage / SPARSE, str(BLOCK)], check=True)
        (stage / SUMS).write_text(checksums(stage), encoding='ascii')
        verify(stage, raw)
        subprocess.run(['mv', '-nT', stage, folder], check=True)
        require(not stage.exists(), f'Output already exists: {folder}')
    print(f'Created {folder}')


def query(*args):
    result = subprocess.run(['fastboot', *args], stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, timeout=10)
    require(result.returncode == 0 and 'FAILED' not in result.stdout,
            f'fastboot {args[-1]} failed: {result.stdout.strip()}')
    return result.stdout


def preflight(serial, size):
    devices = query('devices').split()
    require(devices == [serial, 'fastboot'],
            'Connect only the selected GS865 in bootloader fastboot. Check fastboot devices.')

    def read(key):
        reply = query('-s', serial, 'getvar', key)
        values = re.findall(r'^(?:\(bootloader\) )?' + re.escape(key) + r':[ \t]*(\S+)\s*$',
                            reply, re.MULTILINE)
        require(len(values) == 1, f'Missing or ambiguous fastboot variable: {key}')
        print(f'{key}: {values[0]}')
        return values[0]

    def number(key):
        value = read(key)
        require(re.fullmatch(r'(?:0[xX][0-9a-fA-F]+|[0-9]+)', value), f'Invalid {key}')
        return int(value, 16 if value.lower().startswith('0x') else 10)

    for key, expected in [('product', 'OpenABL'), ('version-bootloader', '1.2'),
                          ('is-userspace', 'no'), ('unlocked', 'yes'), ('current-slot', 'a')]:
        require(read(key) == expected, f'Expected {key}: {expected}')
    require(number('slot-count') == 2, 'Expected two slots')
    require(number('logical-block-size') == BLOCK, 'Expected 4096-byte blocks')
    require(number('max-download-size') >= 512 * MIB, 'Download limit below 512 MiB')
    require(number('partition-size:vm-system_a') == BOOT_SIZE, 'Unexpected vm-system_a size')
    require(number('partition-size:userdata') >= size, 'Expanded image exceeds userdata')
    for partition, expected in ANDROID_IMAGES.items():
        require(number('partition-size:' + partition) == expected, f'Unexpected {partition} size')


def flash(folder, serial, size):
    require(sys.stdin.isatty(), 'Flashing requires an interactive terminal')
    print(f'WARNING: GS865 {serial}: erase Android boot and recovery on BOTH slots:')
    print(', '.join(ANDROID_IMAGES))
    print('Then overwrite userdata and vm-system_a. All existing user data will be lost.')
    print('Confirm the board, active slot a, verified backups and an independent recovery method.')
    phrase = 'ERASE AND FLASH ' + serial
    require(input(f'Type {phrase} to continue: ') == phrase, 'Cancelled')
    require(verify(folder) == size, 'Image size changed')
    # Recovery has its own kernel. Disable both paths before repurposing /data.
    for partition in ANDROID_IMAGES:
        preflight(serial, size)
        print(f'Erasing {partition} on {serial}...', flush=True)
        result = subprocess.run(['fastboot', '-s', serial, 'erase', partition],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        print(result.stdout, end='', flush=True)
        require(result.returncode == 0 and 'FAILED' not in result.stdout and
                re.search(r'\bOKAY\b', result.stdout), f'Erase not acknowledged: {partition}')
    for partition, name in [('userdata', SPARSE), ('vm-system_a', BOOT)]:
        preflight(serial, size)
        print(f'Flashing {partition} on {serial}. Do not disconnect power or USB.', flush=True)
        # A sparse write can take several minutes without a progress update.
        subprocess.run(['fastboot', '-s', serial, '-S', '512M', 'flash', partition,
                        folder / name], check=True)
    print('Four erases and both writes acknowledged. No readback or reboot performed.')


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('action', choices=['check-tools', 'pack', 'verify', 'check', 'flash'],
                        help='check packaging tools, pack on Linux, verify offline, check a device, or erase Android boot/recovery on both slots and flash both images')
    parser.add_argument('--images', type=Path, default=BUILD / 'fastboot',
                        help='image pair directory (default: build/fastboot)')
    parser.add_argument('--serial', help='USB serial from fastboot devices; required for check/flash')
    args = parser.parse_args()
    online = args.action in ('check', 'flash')
    if online and not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]*', args.serial or ''):
        parser.error('provide --serial with the exact USB serial from fastboot devices')
    if not online and args.serial is not None:
        parser.error('--serial is only used with check or flash')
    tools = ['mcopy', 'fsck.fat', 'cpio']
    if args.action in ('check-tools', 'pack'):
        tools += ['losetup', 'blkid', 'debugfs', 'e2fsck', 'mkfs.fat', 'mmd', 'img2simg', 'mv']
    if online:
        tools.append('fastboot')
    missing = [tool for tool in tools if not shutil.which(tool)]
    require(not missing, 'Missing tools: ' + ', '.join(missing))
    if args.action == 'check-tools':
        print('[ready]   UFS packaging tools  ' + ' '.join(tools))
        return
    if args.action == 'pack':
        pack(args.images)
        return
    size = verify(args.images)
    if online:
        preflight(args.serial, size)
        print(f'Preflight passed for {args.serial}. No partitions written.')
    if args.action == 'flash':
        flash(args.images, args.serial, size)


if __name__ == '__main__':
    os.environ['LC_ALL'] = 'C'
    os.umask(0o077)
    try:
        main()
    except (OSError, ValueError, EOFError, struct.error, subprocess.SubprocessError) as error:
        sys.exit(f'Error: {error}')
