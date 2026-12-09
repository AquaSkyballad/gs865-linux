# Boot from the internal UFS

[简体中文](../zh/boot-from-ufs.md)

Before you start, make sure OpenABL is flashed.

Installing an internal root still needs a Debian booted from an SD card first; flashing it
directly over fastboot may be explored later.

The board can boot entirely from its internal UFS: kernel, initramfs and device tree live in a
FAT partition on the UFS, and the root filesystem is an ext4 partition on the same device.
Kernel, device tree, modules and the `init-ufs` initramfs are produced by the
[build guide](build.md).

## Layout

| Element | Where | Notes |
| --- | --- | --- |
| Kernel, initramfs, DTB | FAT16 partition, **4096-byte logical sectors** | 128 MiB is enough; this unit uses a spare partition of that size |
| Root filesystem | ext4 partition on the UFS | Debian arm64, see [root filesystem](rootfs.md) |
| Boot entry | `extlinux/extlinux.conf` in the FAT partition | Read by OpenABL |
| `/init` | Inside the initramfs | [`boot/init-ufs`](../../boot/init-ufs) |

The sector size matters: with a 512-byte FAT, OpenABL enumerates the volume but reports
`no standard boot entries`. Format with `-S 4096`.

## Write the boot partition

### Identify the partition first

The boot partition is the small FAT one, a little over a hundred megabytes. Do not go by a
partition number you remember:

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL /dev/sda
```

Use `vm-system_a` (128 MiB). Prefer the PARTLABEL path: numbers move when the GPT changes,
partlabels do not.

```sh
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL /dev/disk/by-partlabel/vm-system_a
```

`--boot-mkfs` (or a manual `mkfs.vfat`) **wipes** that partition, so read the two commands above
once more before running it. The script refuses a whole disk and anything under 64 MiB, and it
prints the device it resolved before touching it.

The PARTUUID compiled into the initramfs must match this unit, otherwise the boot fails with
`UFS root partition (PARTUUID=…) not found`:

```sh
blkid -s PARTUUID -o value /dev/disk/by-partlabel/userdata   # the root partition here
grep -o 'UFS_UUID=[0-9a-f-]*' boot/init-ufs                  # what init expects
```

### By hand

```sh
sudo mkfs.vfat -F 16 -S 4096 -n GS865UF /dev/disk/by-partlabel/vm-system_a
sudo mount /dev/disk/by-partlabel/vm-system_a /mnt

sudo install -m0644 build/kernel/artifacts/Image    /mnt/Image
sudo install -m0644 build/initrd-init-ufs.gz        /mnt/initrd.gz
sudo install -m0644 build/kernel/artifacts/gs865.dtb /mnt/gs865.dtb

sudo mkdir -p /mnt/extlinux
sudo tee /mnt/extlinux/extlinux.conf >/dev/null <<'EOF'
DEFAULT gs865
LABEL gs865
    LINUX Image
    INITRD initrd.gz
    FDT gs865.dtb
    APPEND console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw
EOF

sudo umount /mnt
```

Or let the rootfs script do it:

```sh
sudo rootfs/gs865-rootfs.sh --boot /dev/disk/by-partlabel/vm-system_a --boot-mkfs --stage boot
```

## Root filesystem

The ext4 root is a normal Debian arm64 installation; `rootfs/gs865-rootfs.sh` can create or
refresh one. Keep `/lib/modules` in step with the kernel that is in the FAT partition.

## Boot

Reboot into OpenABL and pick the internal route. With the default `BootSource=AUTO`, OpenABL
tries internal volumes first, so a card left in the SD slot does not change the outcome.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `no standard boot entries` | FAT formatted with 512-byte sectors, or `extlinux/extlinux.conf` missing |
| `UFS root partition (PARTUUID=…) not found` | The PARTUUID compiled into `boot/init-ufs` does not match this unit |
| Kernel starts but no root | Root partition is not ext4, or the modules do not match the kernel |
| Stops in OpenABL | The FAT partition's files are fragmented or a copy was interrupted; rewrite the partition from scratch |
