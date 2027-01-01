# 4. Install to internal UFS with fastboot

[简体中文](../../zh/installation/ufs.md)

Continue from section 3 in the **`gs865-linux` repository root on the Linux host**. Only the optional Debian reboot command in section 4.4 runs on the board.

> [!CAUTION]
> This route replaces the internal system and user data. To keep Android, [prepare an SD card](sd.md). If you have not checked the board, made backups and built the kernel, [start at section 1](../getting-started.md).

## 4.1 Check the host

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs kmod cpio gzip
sudo apt install python3 dosfstools mtools util-linux android-sdk-libsparse-utils fastboot
# x86_64 hosts only; skip this line on native arm64
sudo apt install qemu-user qemu-user-binfmt
./build.sh check && ./build.sh rootfs --target ufs --check-host
```

`./build.sh check` checks the packer’s tool list without accessing a device. `mtools` provides `mcopy` and `mmd`; `android-sdk-libsparse-utils` provides `img2simg`. Wait for both checks to succeed before creating an image. For `Exec format error` or signature errors, [fix the host environment](../troubleshooting/README.md#build-failures) first.

## 4.2 Create the Debian 13 image

> [!TIP]
> The example selects official Debian mirrors. In mainland China, replace `--region global` with `--region cn` to use Tsinghua University TUNA. [Custom mirrors](../reference/linux/README.md#debian-mirrors)

Run as a regular user with sudo access. The first command creates `build/root.img` (6 GiB by default) and `build/rootfs.uuid`. The second builds the matching initramfs. Neither replaces existing outputs. Save any existing set together before starting. If only the second step fails, retry that step without recreating the filesystem.

```sh
./build.sh rootfs --target ufs --region global &&
    ./build.sh initramfs --target ufs
```

Look for `health check passed` and `Initramfs:`. Keep `build/root.img`, `build/rootfs.uuid` and `build/initrd-init-ufs.gz` together and leave the image unmounted.

> [!NOTE]
> `build/root.img` is a sparse file. Its apparent size is 6 GiB, but the space it occupies on the host depends on its contents and is typically under 2 GB for this build.

## 4.3 Pack and verify

`pack` works with the board disconnected. Leave `build/root.img` unmounted. The output directory `build/fastboot/` must not exist. To keep multiple builds, use the same `--images DIRECTORY` on every script command for a given pair.

```sh
./scripts/fastboot-ufs.py pack &&
    ./scripts/fastboot-ufs.py verify
```

| File in `build/fastboot/` | Purpose |
| --- | --- |
| `gs865-rootfs.sparse.img` | Android sparse image for `userdata`; the expanded size must fit |
| `gs865-boot.img` | Raw FAT16 image for `vm-system_a` |
| `SHA256SUMS` | Checksums for both files, not a signature |

Look for `Image pair OK` and note the UUID for the first login check. Keep both images and their checksum file together and use the checkout that produced them.

## 4.4 Enter fastboot

Connect only the target GS865. First confirm that OpenABL 1.2 is installed as described in [section 2 of the installation guide](../getting-started.md) (`product: OpenABL` and `version-bootloader: 1.2`). By default, OpenABL can boot factory Android. If the device is already in fastboot, continue to section 4.5.

**From factory Android:** Enable USB debugging, authorise the host and run this **on the host**:

```sh
adb reboot bootloader
```

**From Debian:** Run this **on the board**:

```sh
sudo systemctl reboot --reboot-argument=bootloader
```

## 4.5 Check the device without writing

Run the remaining commands in the same terminal **on the host**. List the devices:

```sh
fastboot devices
```

Only the target device should appear. Run the next line, type the full serial from the first column and press Enter:

```sh
read -r serial
```

Check the device and image pair:

```sh
./scripts/fastboot-ufs.py check --serial "$serial"
```

Look for `Preflight passed` and check the displayed serial. The installer requires unlocked OpenABL 1.2 with two slots and `a` active. [If the check fails](../troubleshooting/README.md#fastboot), address the reported condition and leave the slot and partition table unchanged.

## 4.6 Confirm and flash

> [!CAUTION]
> **This erases `boot_a`, `boot_b`, `recovery_a` and `recovery_b`, then overwrites `userdata` and `vm-system_a`. Android and user data will be lost.** Repeat [section 1.6](../getting-started.md) on the host to verify the original backup for this device. Check for all four images and `vm-system_a.img` and have [recovery tools](recovery.md) ready. Skip this step for a kernel-only update.

```sh
./scripts/fastboot-ufs.py flash --serial "$serial"
```

At the interactive prompt, type `ERASE AND FLASH`, a space and the full serial number. The installer rechecks the device and partition sizes before each operation. It requires `OKAY` for all four erases before writing `userdata`, then `vm-system_a`. It leaves `super` and the partition layout intact. A write may show no progress for several minutes. Keep USB and power connected.

**Reboot only after `Four erases and both writes acknowledged`.** A single `OKAY` acknowledges just one operation. If any step fails, keep the output, stay in fastboot and follow [the recovery steps](recovery.md).

```sh
fastboot -s "$serial" reboot
```

The installer preserves the OpenABL boot source. **Section 5: [Boot, change the password and verify UFS](first-boot.md).**
