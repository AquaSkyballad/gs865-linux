#!/usr/bin/env python3
"""Build or check the Qualcomm UFS GPT layout of this board.

The table lives in board/gpt/gs865-partitions.json. Qualcomm's tools use
4096-byte logical sectors and write:

  main   : LBA0 protective MBR, LBA1 header, LBA2..5 entry array (16 KiB)
  backup : entry array (16 KiB), then the header at the last LBA

Only userdata, xbl_config_a and xbl_config_b grow to fill their LUN; every other
range is fixed. Partition unique GUIDs are derived from disk GUID + LUN + label,
so rebuilding the same disk twice yields the same bytes.

Experimental: only checked against 128 GB units; not validated on other
capacities or on a damaged table.

The tool never writes to a block device. It builds image files; flashing them is
a separate, deliberate step.

Usage:
  make-gpt.py build --lun 4 --sectors 524288 \\
                    --disk-guid 91a83f8e371416d1e252987309d0883e --out gpt4.bin
  make-gpt.py verify --lun 4 --sectors 524288 \\
                     --disk-guid 91a83f8e371416d1e252987309d0883e --file gpt4.bin
  make-gpt.py check --lun 4 --device /dev/sde [--sectors 524288]
"""
import argparse
import json
import os
import struct
import sys
import uuid
import zlib

SECTOR = 4096
ARRAY_SECTORS = 4
NS = uuid.UUID("6ba7b810-9dad-11d1-80b4-00c04fd430c8")
BLKGETSIZE64 = 0x80081272

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = os.path.normpath(os.path.join(HERE, "..", "board", "gpt", "gs865-partitions.json"))


def spec_for(lun):
    data = json.load(open(SPEC))
    key = str(lun)
    if key not in data["luns"]:
        raise SystemExit("LUN %s is not in %s" % (key, SPEC))
    return data["sector_size"], data["luns"][key]


def raw_guid(canonical):
    """Canonical GUID string -> the 16 bytes as stored on disk."""
    h = canonical.replace("-", "")
    if len(h) != 32:
        raise SystemExit("not a GUID: %s" % canonical)
    b = bytes.fromhex(h)
    return bytes([b[3], b[2], b[1], b[0], b[5], b[4], b[7], b[6],
                  b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]])


def canonical(raw):
    return ("%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%s"
            % (raw[3], raw[2], raw[1], raw[0], raw[5], raw[4], raw[7], raw[6],
               raw[8], raw[9], raw[10:16].hex()))


def guid_for(disk_guid, lun, label):
    return uuid.uuid5(NS, "%s:%s:%s" % (disk_guid, lun, label)).hex


def build_entries(lun, parts, num_entries, disk_guid):
    tbl = bytearray(num_entries * 128)
    for i, p in enumerate(parts):
        off = i * 128
        tbl[off:off + 16] = raw_guid(p["type"])
        tbl[off + 16:off + 32] = raw_guid(guid_for(disk_guid, lun, p["label"]))
        struct.pack_into("<QQQ", tbl, off + 32, p["first"], p["last"], int(p["attr"], 16))
        name = p["label"].encode("utf-16-le")[:70]
        tbl[off + 56:off + 56 + len(name)] = name
    return bytes(tbl)


def make_header(my_lba, alt_lba, first_usable, last_usable, disk_guid,
                entry_lba, num_entries, entry_size, entries_crc):
    hdr = bytearray(92)
    hdr[0:8] = b"EFI PART"
    struct.pack_into("<I", hdr, 8, 0x00010000)
    struct.pack_into("<I", hdr, 12, 92)
    struct.pack_into("<I", hdr, 16, 0)
    struct.pack_into("<I", hdr, 20, 0)
    struct.pack_into("<Q", hdr, 24, my_lba)
    struct.pack_into("<Q", hdr, 32, alt_lba)
    struct.pack_into("<Q", hdr, 40, first_usable)
    struct.pack_into("<Q", hdr, 48, last_usable)
    hdr[56:72] = raw_guid(disk_guid)
    struct.pack_into("<Q", hdr, 72, entry_lba)
    struct.pack_into("<I", hdr, 80, num_entries)
    struct.pack_into("<I", hdr, 84, entry_size)
    struct.pack_into("<I", hdr, 88, entries_crc)
    struct.pack_into("<I", hdr, 16, zlib.crc32(bytes(hdr)) & 0xFFFFFFFF)
    return bytes(hdr)


def protective_mbr():
    buf = bytearray(SECTOR)
    buf[0x1BE:0x1C2] = bytes([0x00, 0x00, 0x01, 0x00])
    buf[0x1C2] = 0xEE
    buf[0x1C3:0x1C6] = b"\xff\xff\xff"
    struct.pack_into("<I", buf, 0x1C6, 1)
    buf[0x1CA:0x1CE] = b"\xff\xff\xff\xff"
    buf[0x1FE:0x200] = b"\x55\xaa"
    return bytes(buf)


def build(lun, sectors, disk_guid):
    _, cfg = spec_for(lun)
    parts = [dict(p) for p in cfg["partitions"]]
    ne = cfg["num_entries"]
    if len(parts) > ne:
        raise SystemExit("LUN %d has %d partitions but only %d GPT slots"
                         % (lun, len(parts), ne))
    labels = [p["label"] for p in parts]
    if len(set(labels)) != len(labels):
        raise SystemExit("LUN %d has duplicate labels" % lun)

    last_usable = sectors - 2 - ARRAY_SECTORS
    if last_usable <= cfg["first_usable"]:
        raise SystemExit("LUN %d: %d sectors is too small for a GPT" % (lun, sectors))
    for p in parts:
        if p.get("grow"):
            p["last"] = last_usable
        if p["last"] > last_usable:
            raise SystemExit("LUN %d: %s ends at %d, past last usable LBA %d "
                             "(pass the real LUN size, in 4096-byte sectors)"
                             % (lun, p["label"], p["last"], last_usable))
        if p["first"] < cfg["first_usable"]:
            raise SystemExit("LUN %d: %s starts before first usable LBA" % (lun, p["label"]))

    entries = build_entries(str(lun), parts, ne, disk_guid)
    crc = zlib.crc32(entries) & 0xFFFFFFFF
    alt = sectors - 1
    pad = b"\0" * (ARRAY_SECTORS * SECTOR - len(entries))
    main = (protective_mbr()
            + make_header(1, alt, cfg["first_usable"], last_usable, disk_guid,
                          2, ne, 128, crc).ljust(SECTOR, b"\0")
            + entries + pad)
    backup = (entries + pad
              + make_header(alt, 1, cfg["first_usable"], last_usable, disk_guid,
                            alt - ARRAY_SECTORS, ne, 128, crc).ljust(SECTOR, b"\0"))
    return main, backup, parts, last_usable


def device_sectors(path):
    if not path.startswith("/dev/"):
        return os.path.getsize(path) // SECTOR
    import fcntl  # Linux only; imported here so build/verify work anywhere
    fd = os.open(path, os.O_RDONLY)
    try:
        buf = fcntl.ioctl(fd, BLKGETSIZE64, b"\0" * 8)
        return struct.unpack("<Q", buf)[0] // SECTOR
    finally:
        os.close(fd)


def read_gpt(path):
    if path.startswith("/dev/"):
        fd = os.open(path, os.O_RDONLY)
        try:
            hdr = os.pread(fd, 92, SECTOR)
            if hdr[:8] != b"EFI PART":
                raise SystemExit("%s: no GPT header at LBA1" % path)
            el = struct.unpack_from("<Q", hdr, 72)[0]
            ne = struct.unpack_from("<I", hdr, 80)[0]
            es = struct.unpack_from("<I", hdr, 84)[0]
            tbl = os.pread(fd, ne * es, el * SECTOR)
        finally:
            os.close(fd)
        whole = None
    else:
        whole = open(path, "rb").read()
        hdr = whole[SECTOR:SECTOR + 92]
        if hdr[:8] != b"EFI PART":
            raise SystemExit("%s: no GPT header at LBA1" % path)
        el = struct.unpack_from("<Q", hdr, 72)[0]
        ne = struct.unpack_from("<I", hdr, 80)[0]
        es = struct.unpack_from("<I", hdr, 84)[0]
        tbl = whole[el * SECTOR:el * SECTOR + ne * es]

    parts = []
    for i in range(ne):
        e = tbl[i * es:(i + 1) * es]
        if len(e) < es or e[:16] == b"\0" * 16:
            continue
        f, l, a = struct.unpack_from("<QQQ", e, 32)
        parts.append(dict(type=canonical(e[0:16]),
                          label=e[56:128].decode("utf-16-le").rstrip("\0"),
                          first=f, last=l, attr="0x%016x" % a))
    return dict(my=struct.unpack_from("<Q", hdr, 24)[0],
                alt=struct.unpack_from("<Q", hdr, 32)[0],
                ne=ne, es=es, parts=parts, whole=whole, header=hdr)


def compare(lun, sectors, disk_guid, path):
    main, backup, parts, last_usable = build(lun, sectors, disk_guid)
    got = read_gpt(path)
    problems = []
    if len(parts) != len(got["parts"]):
        problems.append("partition count %d in table, %d in image"
                        % (len(parts), len(got["parts"])))
    for pa, pb in zip(parts, got["parts"]):
        if pa["label"] != pb["label"]:
            problems.append("slot mismatch: %s vs %s" % (pa["label"], pb["label"]))
            continue
        if pa["type"] != pb["type"]:
            problems.append("%s: type GUID differs" % pa["label"])
        if (pa["first"], pa["last"]) != (pb["first"], pb["last"]):
            problems.append("%s: range %d-%d vs %d-%d"
                            % (pa["label"], pa["first"], pa["last"],
                               pb["first"], pb["last"]))
        if pa["attr"] != pb["attr"]:
            problems.append("%s: attribute %s vs %s (runtime state may differ)"
                            % (pa["label"], pa["attr"], pb["attr"]))
    print("LUN %d: %d partitions, last usable LBA %d, device/file sectors %d"
          % (lun, len(got["parts"]), last_usable, sectors))
    if got["whole"] is not None:
        body = bytearray(got["header"])
        body[16:20] = b"\0" * 4
        hdr_ok = (zlib.crc32(bytes(body)) & 0xFFFFFFFF) == \
                 struct.unpack_from("<I", got["header"], 16)[0]
        ne, es = got["ne"], got["es"]
        arr = got["whole"][2 * SECTOR:2 * SECTOR + ne * es]
        arr_ok = (zlib.crc32(arr) & 0xFFFFFFFF) == \
                 struct.unpack_from("<I", got["header"], 88)[0]
        print("image header CRC %s, entry CRC %s%s"
              % ("ok" if hdr_ok else "BAD", "ok" if arr_ok else "differs",
                 "" if arr_ok else " (free slots may hold leftovers)"))
    for p in problems:
        print("  " + p)
    print("RESULT:", "layout matches" if not problems else "differences above")
    return 0 if not problems else 1


def cmd_build(args):
    main, backup, parts, last_usable = build(args.lun, args.sectors, args.disk_guid)
    open(args.out, "wb").write(main)
    open(args.out + ".backup", "wb").write(backup)
    print("LUN %d: %d partitions, last usable LBA %d" % (args.lun, len(parts), last_usable))
    print("wrote %s (%d bytes) and %s.backup (%d bytes)"
          % (args.out, len(main), args.out, len(backup)))
    return 0


def cmd_verify(args):
    return compare(args.lun, args.sectors, args.disk_guid, args.file)


def cmd_check(args):
    sectors = args.sectors
    if sectors is None:
        if args.device.startswith("/dev/"):
            try:
                sectors = device_sectors(args.device)
                print("device size: %d sectors (4096 bytes each)" % sectors)
            except OSError as exc:
                raise SystemExit("cannot read the size of %s (%s); pass --sectors"
                                 % (args.device, exc))
        else:
            got = read_gpt(args.device)
            sectors = got["alt"] + 1
            print("image declares %d sectors (4096 bytes each)" % sectors)
    try:
        read_gpt(args.device)
    except SystemExit as exc:
        print("%s" % exc)
        print("the header is unreadable; rebuild from the table with --sectors")
        return 2
    return compare(args.lun, sectors, args.disk_guid or "00" * 16, args.device)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build")
    b.add_argument("--lun", type=int, required=True)
    b.add_argument("--sectors", type=int, required=True, help="LUN size in 4096-byte sectors")
    b.add_argument("--disk-guid", required=True, help="32 hex chars, unique per unit")
    b.add_argument("--out", required=True, help="main GPT image; .backup is written next to it")
    b.set_defaults(func=cmd_build)

    v = sub.add_parser("verify")
    v.add_argument("--lun", type=int, required=True)
    v.add_argument("--sectors", type=int, required=True)
    v.add_argument("--disk-guid", required=True)
    v.add_argument("--file", required=True)
    v.set_defaults(func=cmd_verify)

    c = sub.add_parser("check")
    c.add_argument("--lun", type=int, required=True)
    c.add_argument("--device", required=True, help="/dev/sdX of that LUN")
    c.add_argument("--sectors", type=int, help="optional; read from the device when omitted")
    c.add_argument("--disk-guid", help="optional, defaults to zeros")
    c.set_defaults(func=cmd_check)

    args = ap.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
