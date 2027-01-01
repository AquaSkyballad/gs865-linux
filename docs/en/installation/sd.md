# 4. Prepare a Debian boot card

[简体中文](../../zh/installation/sd.md)

Continue from section 3 in the **`gs865-linux` repository root on the Linux host**. Both Debian and the boot files go on the card, keeping the internal Android system. For a first installation, [complete the preparation and build](../getting-started.md) first.

## 4.1 Prepare the SD boot files

Skip the second line (QEMU) on native arm64 hosts.

```sh
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs dosfstools kmod
sudo apt install qemu-user qemu-user-binfmt
./build.sh rootfs --target sd --check-host && ./build.sh initramfs --target sd
```

## 4.2 Create the Debian root image for the card

Run the image builder as a regular user with sudo access. Save any existing `build/sd/root.img` elsewhere first. The SD image uses the same Server packages, firmware, audio routing and board services as UFS.

```sh
./build.sh rootfs --target sd --region global
```

Wait for `e2fsck` to pass before writing the card. See [first login](first-boot.md) for the initial password and SSH setup.

## 4.3 Partition and format

> [!CAUTION]
> **Formatting erases the SD card.** Connect it with a reader. In your disk utility, identify the newly attached device by its size and back up the files on it.

Use an MBR partition table with two partitions: the first is FAT32 and carries the boot files,
the second is exFAT and carries the root filesystem. Mark the FAT32 partition active. 1 GB is
enough for the first partition; give the rest to the second.

| Partition | Format | Contents |
| --- | --- | --- |
| First (boot) | FAT32, 4 KiB clusters | `Image`, `gs865.dtb`, `initrd.gz`, `extlinux/extlinux.conf` |
| Second (root filesystem) | exFAT | `root.img`; allow at least 6 GiB |

Start with an empty first partition. Text files on the card use LF line endings, and
the names and the case of the fields in `extlinux.conf` must match what the build produces.

## 4.4 Copy the files and boot

Copy the files in this order. Create `extlinux/` on the first partition.

| Host file | Location on the card |
| --- | --- |
| `build/kernel/artifacts/Image` | First partition `/Image` |
| `build/kernel/artifacts/gs865.dtb` | First partition `/gs865.dtb` |
| `build/initrd-init-sd.gz` | First partition `/initrd.gz` (rename it) |
| `boot/extlinux/extlinux.conf` | First partition `/extlinux/extlinux.conf` |
| `build/sd/root.img` | Second partition `/root.img` |

Wait for the copy to finish, eject safely and insert the card with the board powered off. **Section 5: [Log in and verify the boot device](first-boot.md).** To keep Android, do not proceed with UFS installation.

> [!NOTE]
> On the GS865, you cannot use a USB keyboard to change boot settings in OpenABL.
