# Boot from the internal UFS

[简体中文](../../zh/installation/ufs.md)

Make sure [OpenABL](openabl.md) is installed on the GS865. **Choose one** installation method:

- Without an SD card: build the images on a Linux host and flash `userdata` and `vm-system_a` with fastboot.
- From SD: install the root on the board, then write the boot partition. Skip these commands if you installed with fastboot.

**Both methods replace the existing system and user data.** Back up your data, both target partitions and the files needed for recovery. Have a working SD rescue system or a 9008 recovery setup ready. Keep power stable and do not change the GPT.

## Layout

| Element | Where | Notes |
| --- | --- | --- |
| Kernel, initramfs, DTB | `vm-system_a`, 128 MiB FAT16 | **4096-byte logical sectors** |
| Root filesystem | `userdata`, ext4 | Debian arm64, see [root filesystem](rootfs.md) |
| Boot entry | `extlinux/extlinux.conf` in the FAT partition | Read by OpenABL |
| `/init` | Inside the initramfs | [`boot/init-ufs`](../../../boot/init-ufs) |

The sector size matters: with a 512-byte FAT, OpenABL enumerates the volume but reports
`no standard boot entries`. Format with `-S 4096`.

## Install with fastboot (no SD card)

### Pack the images on the host

Follow the [build guide](build.md) to prepare the kernel, device tree, modules and static arm64 BusyBox, then [build the UFS root image on the host](rootfs.md#building-a-ufs-root-image-on-the-host). The last step produces the matching `initrd-init-ufs.gz`. From the repository root, run:

```sh
sudo apt install python3 dosfstools mtools e2fsprogs util-linux cpio android-sdk-libsparse-utils fastboot
./scripts/fastboot-ufs.py pack
```

`pack` works offline. It reads the unmounted `build/root.img`, `build/initrd-init-ufs.gz`, `Image` and `gs865.dtb` in `build/kernel/artifacts/`, and `boot/extlinux/extlinux.conf` from the repository. It checks the ext4 UUID against `/etc/fstab` and the initramfs, reads back the FAT files and compares the SHA256 of the expanded sparse image with that of the raw root image.

| File in `build/fastboot/` | Purpose |
| --- | --- |
| `gs865-rootfs.sparse.img` | Android sparse image for `userdata`; the expanded size must fit |
| `gs865-boot.img` | Raw FAT16 image for `vm-system_a` |
| `SHA256SUMS` | Checksums for both files, not a signature |

The output directory must not exist. To keep multiple builds, use the same `--images DIRECTORY` on each command for a given pair. Use only trusted images and their matching checkout. Do not substitute `root.img`, a compressed archive or a boot image from another build. To repeat the offline checks:

```sh
./scripts/fastboot-ufs.py verify
```

### Enter OpenABL and check the target without writing

Connect only the target GS865. Hold Delete on a USB keyboard at power-on to enter the OpenABL menu. If the board is running Debian, you can instead run this **on the board**:

```sh
sudo systemctl reboot --reboot-argument=bootloader
```

Run the following commands in the same terminal **on the host**. Identify the single device listed by `fastboot devices`. At `read`, enter the serial number from the first column. `OpenABL` identifies the bootloader, not the board model.

```sh
fastboot devices
read -r serial
./scripts/fastboot-ufs.py check --serial "$serial"
```

`check` verifies the images and queries the device without writing partitions. It requires an unlocked OpenABL 1.2 bootloader in fastboot mode (not fastbootd), two slots with `a` active, 4096-byte logical blocks and a download limit of at least 512 MiB. `vm-system_a` must be 128 MiB and `userdata` must fit the expanded root image. If any check fails, stop and check the target. Do not switch slots or rebuild the partition table.

### Confirm and flash

**This is not a kernel update command.** Confirm the target, backups and recovery method before running it:

```sh
./scripts/fastboot-ufs.py flash --serial "$serial"
```

At the interactive prompt, type `FLASH`, a space and the full serial number. The script uses `-S 512M` to write `userdata` first. Only after success does it check the device again and write `vm-system_a`. A write may show no progress for several minutes. Keep USB and power connected. The script does not erase other partitions, change the boot source or reboot automatically.

The two writes are not atomic. If either fails, keep the output and stay in fastboot. Do not boot an incomplete installation. Resolve the error and check your backups before reflashing the complete pair or restoring from a rescue system. `OKAY` acknowledges a write; it is not a readback check.

Only after both writes succeed, run this command and skip to [Boot](#boot):

```sh
fastboot -s "$serial" reboot
```

## Install from SD on the board

Use the on-board procedure in [Root filesystem](rootfs.md) to install Debian on `userdata`, then [build](build.md) `init-ufs` with its ext4 UUID. Do not reformat `userdata` after building the initramfs.

### Identify the partition first

Identify the boot partition by name and size, not by partition number or existing filesystem type:

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL /dev/sda
```

Use the PARTLABEL path for `vm-system_a` and confirm its size is 128 MiB:

```sh
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL /dev/disk/by-partlabel/vm-system_a
```

`--boot-mkfs` (or a manual `mkfs.vfat`) **wipes** that partition, so read the two commands above
once more before running it. The script refuses a whole disk and anything under 64 MiB, and it
prints the device it resolved before touching it.

**Compare the UUIDs before writing.** On the board booted from SD, make sure `gzip`, GNU `cpio` and `blkid` are available. Copy the boot artifacts from the host, keeping their paths. Run these commands on the board. Both values must be nonempty and equal. If they differ, stop and rebuild the initramfs with the filesystem UUID of `userdata`, not its GPT PARTUUID.

```sh
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
gzip -dc build/initrd-init-ufs.gz | cpio -i --quiet --to-stdout rootfs.uuid
```

`boot/init-ufs` looks only under the onboard UFS controller for a partition named `userdata` with the matching ext4 UUID. Zero or multiple matches lead to a diagnostic shell, not an SD or USB fallback. Choose one of the two methods below. The script checks the UUID again before formatting the boot partition.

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

Do not reinstall the root after writing the boot files. Check that `/lib/modules` matches the kernel on the FAT partition.

## Boot

OpenABL tries internal volumes first with `BootSource=AUTO`. If the boot source is fixed to SD, choose internal boot or restore AUTO in the OpenABL menu. Complete [first login](../getting-started.md#4-first-boot), then check the root on the board:

```sh
findmnt -n -o SOURCE,FSTYPE,UUID /
readlink -f /dev/disk/by-partlabel/userdata
```

The root should be the partition returned by the second command, with type `ext4` and the UUID printed by `verify` or embedded in the matching initramfs. `/dev/loop0` indicates the SD image is still running. After a fastboot installation the filesystem retains the image size; it does not automatically grow to fill the partition.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `no standard boot entries` | FAT formatted with 512-byte sectors, or `extlinux/extlinux.conf` missing |
| `UFS userdata (ext4 UUID=…) not found` | Check the onboard UFS, GPT name `userdata` and ext4 UUID. Compare against the actual initramfs as shown above. |
| `ambiguous UFS userdata` | More than one internal UFS partition matches. Check the partitions and the source of the images. |
| Kernel starts but no root | Root partition is not ext4, or the modules do not match the kernel |
| Stops in OpenABL | The FAT partition's files are fragmented or a copy was interrupted; rewrite the partition from scratch |
