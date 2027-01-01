# 4. Prepare a Debian boot card

[简体中文](../../zh/installation/sd.md)

Continue from section 3 in the **`gs865-linux` repository root on the Linux host**. Both Debian and the boot files go on the card, keeping the internal Android system. For a first installation, [complete the preparation and build](../getting-started.md) first.

## 4.1 Prepare the SD boot files

Skip the second line (QEMU) on native arm64 hosts.

```sh
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs dosfstools mtools cpio kmod
sudo apt install qemu-user qemu-user-binfmt
./build.sh sd --check-host
```

## 4.2 Build Debian Server and the boot partition

Run as a regular user with sudo access. Move any existing `build/sd/` and `build/initrd-init-sd.gz` aside together. This prepares the kernel and BusyBox, creates the root image and SD initramfs, then packs and verifies the first partition. It does not write the card.

```sh
./build.sh sd --region global
```

Wait for `Server build complete: sd` before continuing.

> [!NOTE]
> To build manually, see [Settings and step-by-step retries](../reference/linux/README.md#full-builds).

## 4.3 Recheck the boot partition

Verification runs automatically. Before writing the card you can use the same build inputs to recheck `boot.fat32.img.sha256`, the filesystem, file contents and contiguous cluster chains:

```sh
./build.sh sd-boot verify
```

The boot volume contains `Image`, `gs865.dtb`, the SD `initrd.gz` and `extlinux/extlinux.conf`. Avoid overwriting individual files on the card: fragmentation can prevent OpenABL from booting.

## 4.4 Prepare the card and boot

> [!CAUTION]
> Partitioning or formatting can destroy data. Back up the card and check the reader, capacity and partition numbers. Write `boot.fat32.img` **only to the first partition, never to the whole card**. A whole-card write would overwrite the partition table. Do not copy the boot image as a regular file.

Use a disk utility to prepare an MBR card with 512-byte logical sectors. Start the first partition at 1 MiB (LBA 2048), mark it active, set its type to FAT32 LBA (0x0c) and allocate 1 GiB (not decimal 1 GB). An existing larger first partition is fine; the boot volume will not use the extra space. Format the remaining partition as exFAT and allow more free space than the full root image size (6 GiB by default).

| Host file | Action |
| --- | --- |
| `build/sd/boot.fat32.img` | Unmount the first partition and use the disk utility's Restore Partition Image action to write the image to that partition. It already contains FAT32 with 4 KiB clusters. Do not reformat it. |
| `build/sd/root.img` | Mount the second partition and copy the image to its top level as a regular file named `root.img`. |

Use the same kernel artifacts for both images. Wait for writes to finish, eject safely and insert the card with the board powered off. **Section 5: [Log in and verify the boot device](first-boot.md).**

> [!NOTE]
> On the GS865, you cannot use a USB keyboard to change boot settings in OpenABL.
