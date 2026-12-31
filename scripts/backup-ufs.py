#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Back up GS865 UFS over EDL, or verify a backup offline. See docs/en/getting-started.md."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
from struct import unpack_from
import subprocess
import sys
from typing import NamedTuple
import xml.etree.ElementTree as ET
from zlib import crc32


SECTOR = 4096
LUNS = range(6)
EXCLUDED = {'userdata', 'super'}
REQUIRED = set('abl_a abl_b misc persist devinfo modemst1 modemst2 fsg fsc '
               'keystore cdt frp nvdata1 nvdata2 vm-system_a boot_a boot_b recovery_a recovery_b'.split())
SUMS = 'SHA256SUMS'


class Read(NamedTuple):
    name: str
    lun: int
    start: str
    sectors: int


def require(ok, message):
    if not ok:
        raise ValueError(message)


def regular(path):
    require(not path.is_symlink() and path.is_file(), f'Missing or unsafe file: {path}')
    return path.stat().st_size


def check_size(folder, item):
    size = regular(folder / item.name)
    expected = item.sectors * SECTOR
    require(size == expected, f'{item.name}: expected {expected} bytes, got {size}')


def gpt_reads():
    # The last LBA varies with capacity. Firehose resolves it on each LUN.
    for lun in LUNS:
        yield Read(f'gpt-main{lun}.bin', lun, '0', 6)
        yield Read(f'gpt-backup{lun}.bin', lun, 'NUM_DISK_SECTORS-5.', 5)


def table(folder, item, backup):
    check_size(folder, item)
    data = (folder / item.name).read_bytes()
    index = 4 if backup else 1
    h = data[index * SECTOR:(index + 1) * SECTOR]
    size, checksum = unpack_from('<II', h, 12)
    require(h[:8] == b'EFI PART' and 92 <= size <= SECTOR and
            crc32(h[:16] + bytes(4) + h[20:size]) == checksum,
            f'Invalid GPT header or CRC: {item.name}')
    here, other, low, high = unpack_from('<QQQQ', h, 24)
    first, last = (other, here) if backup else (here, other)
    start, count, width, crc = unpack_from('<QIII', h, 72)
    require(first == 1 and 6 <= low <= high < last - 4 and
            start == (last - 4 if backup else 2) and 0 < count <= 128 and width == 128,
            f'Unsupported GPT layout: {item.name}')
    offset = 0 if backup else 2 * SECTOR
    entries = data[offset:offset + count * width]
    require(crc32(entries) == crc, f'Invalid GPT entry CRC: {item.name}')
    return last, low, high, h[56:72], entries


def partition_reads(folder):
    names = set()
    reads = []
    tables = iter(gpt_reads())
    for lun in LUNS:
        primary = table(folder, next(tables), False)
        require(primary == table(folder, next(tables), True), f'GPT mismatch: LUN {lun}')
        _, low, high, _, entries = primary
        spans = []
        for pos in range(0, len(entries), 128):
            entry = entries[pos:pos + 128]
            if entry[:16] == bytes(16):
                continue
            name = entry[56:].decode('utf-16le').rstrip('\0')
            require(re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.-]*', name) and name.lower() not in names,
                    f'Invalid or duplicate partition name: {name!r}')
            names.add(name.lower())
            begin, end = unpack_from('<QQ', entry, 32)
            require(low <= begin <= end <= high, f'Out of bounds: {name}')
            # Check excluded ranges too: no other read may overlap them.
            require(all(end < a or begin > b for a, b in spans), f'Overlapping partition: {name}')
            spans.append((begin, end))
            if name.lower() not in EXCLUDED:
                reads.append(Read(name + '.img', lun, str(begin), end - begin + 1))
    missing = (REQUIRED | EXCLUDED) - names
    require(not missing, 'Missing partitions: ' + ', '.join(sorted(missing)))
    return reads


def edl_device():
    devices = []
    for port in Path('/sys/bus/usb/devices').iterdir():
        if not (port / 'idVendor').exists():
            continue
        if ((port / 'idVendor').read_text().strip() == '05c6' and
                (port / 'idProduct').read_text().strip() == '9008'):
            serial = port / 'serial'
            devices.append((port.name, serial.read_text().strip() if serial.exists() else ''))
    require(len(devices) == 1, f'Expected one EDL device (05c6:9008), found {len(devices)}')
    return devices[0]


def check_space(folder, reads):
    size = sum(item.sectors for item in reads) * SECTOR
    require(shutil.disk_usage(folder).free >= size + 1024 * 1024,
            f'Not enough free space for {size} bytes in {folder}')
    return size


def read_ufs(qdl, loader, folder, device, reads, xml):
    require(edl_device() == device, 'EDL port or USB serial changed; use the same board and port')
    check_space(folder, reads)
    # Never pass a factory XML or a saved read list back to qdl.
    root = ET.Element('data')
    for item in reads:
        require(not os.path.lexists(folder / item.name), f'Output already exists: {item.name}')
        ET.SubElement(root, 'read', SECTOR_SIZE_IN_BYTES=str(SECTOR),
                      physical_partition_number=str(item.lun), start_sector=item.start,
                      num_partition_sectors=str(item.sectors), filename=item.name)
    with (folder / xml).open('xb') as f:
        ET.ElementTree(root).write(f)
    print(f'Reading {len(reads)} files from USB port {device[0]}. qdl resets the board afterwards.',
          flush=True)
    subprocess.run([qdl, '--storage=ufs', str(loader), xml], cwd=folder, check=True)
    for item in reads:
        check_size(folder, item)


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(4 * 1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def checksums(folder):
    # Derive the complete file set from the GPT, not the saved XML or manifest.
    reads = list(gpt_reads()) + partition_reads(folder)
    expected = {item.name for item in reads}
    actual = {p.name for p in folder.iterdir() if p.match('gpt-*.bin') or p.match('*.img')}
    require(actual == expected, 'Missing or unexpected images: ' + ', '.join(sorted(actual ^ expected)))
    lines = []
    for item in reads:
        check_size(folder, item)
        lines.append(f'{digest(folder / item.name)}  {item.name}')
    return lines


def verify(folder):
    manifest = folder / SUMS
    require(0 < regular(manifest) <= 1024 * 1024, f'Invalid manifest: {manifest}')
    saved = manifest.read_text(encoding='ascii').splitlines()
    lines = checksums(folder)
    for line in set(lines) - set(saved):
        raise ValueError('Missing or incorrect SHA256: ' + line.split('  ')[1])
    require(sorted(saved) == sorted(lines), f'Unexpected or duplicate entries in {SUMS}')
    print(f'Verified {len(lines)} files: {folder}')


def backup(loader, folder):
    require(sys.stdin.isatty(), 'Backup needs an interactive terminal for the second EDL connection')
    qdl = shutil.which('qdl')
    require(qdl, 'Install qdl with XML read support')
    qdl = str(Path(qdl).resolve())
    require(regular(loader) > 0, f'Empty programmer: {loader}')
    with loader.open('rb') as f:
        require(f.read(4) == b'\x7fELF', 'Expected a Firehose ELF programmer')
    loader = loader.resolve()
    require(not os.path.lexists(folder), f'Choose a new backup directory: {folder}')
    repo = Path(__file__).resolve().parent.parent
    require(repo not in folder.resolve().parents, 'Keep private backups outside the repository')
    device = edl_device()
    folder.mkdir(mode=0o700)
    print(f'Backup directory: {folder.resolve()}', flush=True)
    read_ufs(qdl, loader, folder, device, list(gpt_reads()), 'tables.xml')
    reads = partition_reads(folder)
    size = check_space(folder, reads)
    print(f'GPT OK: {len(reads)} partitions, {size / 2**30:.2f} GiB. Skipping userdata and super.')
    print('Wait for reset, then put the SAME board back in EDL (9008) on the SAME USB port.')
    require(input('Press Enter when ready, or Ctrl+C to cancel: ') == '', 'Cancelled')
    require(partition_reads(folder) == reads, 'Partition layout changed')
    read_ufs(qdl, loader, folder, device, reads, 'partitions.xml')
    print('Checking sizes and calculating SHA256...', flush=True)
    lines = checksums(folder)
    with (folder / SUMS).open('x', encoding='ascii') as f:
        f.write('\n'.join(lines) + '\n')
    print(f'Backup complete: {len(lines)} files. Run verify on your copy before flashing.')


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    actions = parser.add_subparsers(dest='action', required=True)
    save = actions.add_parser('backup', help='read GPTs and partitions in two EDL sessions',
                              allow_abbrev=False)
    save.add_argument('--loader', type=Path, required=True, help='matching prog_firehose_ddr.elf')
    save.add_argument('--output', type=Path, required=True, help='new directory outside the checkout')
    check = actions.add_parser('verify', help='check GPTs, sizes and SHA256 offline', allow_abbrev=False)
    check.add_argument('directory', type=Path, help='backup directory containing SHA256SUMS')
    args = parser.parse_args()
    if args.action == 'backup':
        backup(args.loader, args.output)
    else:
        verify(args.directory)


if __name__ == '__main__':
    os.umask(0o077)
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        sys.exit('\nCancelled. Keep partial files separate and retry in a new directory.')
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(f'Error: {exc}')
