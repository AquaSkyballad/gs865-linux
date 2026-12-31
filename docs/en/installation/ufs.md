# 4. Install to internal UFS with fastboot

[简体中文](../../zh/installation/ufs.md)

Continue from section 3 in the **`gs865-linux` repository root on the Linux host**. Only the optional Debian reboot command in section 4.4 runs on the board.

> [!CAUTION]
> This route replaces the internal system and user data. To keep Android, [prepare an SD card](sd.md). If you have not checked the board, made backups and built the kernel, [start at section 1](../getting-started.md).

## 4.1 Check the host

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs kmod cpio gzip
# x86_64 hosts only; skip this line on native arm64
sudo apt install qemu-user qemu-user-binfmt
./rootfs/gs865-rootfs.sh --check-host
```

Wait for `bootstrap prerequisites found` before creating an image. For `Exec format error` or signature errors, [fix the host environment](../troubleshooting/README.md#build-failures) first.

## 4.2 Create the Debian 13 image

> [!TIP]
> The example selects official Debian mirrors. In mainland China, replace `--region global` with `--region cn` to use Tsinghua University TUNA. [Custom mirrors](../reference/linux/README.md#debian-mirrors)

Run the entire block together. It creates a 6 GiB `build/root.img` and stops if a file or symlink already exists there. The final `-f` replaces `build/initrd-init-ufs.gz`. To keep an existing build, move its complete set of files aside first.

```sh
(
    set -eu
    ./rootfs/gs865-rootfs.sh --check-host
    mkdir -p build
    image=build/root.img
    test ! -e "$image" && test ! -L "$image" || exit 1
    krel=$(cat build/kernel/build/include/config/kernel.release)
    test -s "build/kernel/artifacts/modules/lib/modules/$krel/modules.dep"
    truncate -s 6G "$image"
    mkfs.ext4 -U random -L gs865-root "$image"
    mp=$(mktemp -d "$PWD/build/ufs-root.XXXXXXXX")
    sudo mount -o loop "$image" "$mp"
    trap 'sudo umount "$mp" && rmdir "$mp"' EXIT
    sudo rootfs/gs865-rootfs.sh --region global --target "$mp" --stage bootstrap,packages,config,payload,net
    sudo mkdir -p "$mp/lib/modules"
    sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" "$mp/lib/modules/"
    sudo depmod -b "$mp" "$krel"
    sudo rootfs/gs865-rootfs.sh --target "$mp" --stage verify
    sudo umount "$mp"
    trap - EXIT
    rmdir "$mp"
    e2fsck -fn "$image"
    ./scripts/build-initramfs.sh -i init-ufs -f
)
```

Look for `health check passed` and `Initramfs:`. Keep `build/root.img`, `build/rootfs.uuid` and `build/initrd-init-ufs.gz` together and leave the image unmounted.

> [!NOTE]
> `build/root.img` is a sparse file. Its apparent size is 6 GiB, but the space it occupies on the host depends on its contents and is typically under 2 GB for this build.

## 4.3 Pack and verify

`pack` works with the board disconnected. Leave `build/root.img` unmounted. The output directory `build/fastboot/` must not exist. To keep multiple builds, use the same `--images DIRECTORY` on every script command for a given pair.

```sh
sudo apt install python3 dosfstools mtools e2fsprogs util-linux cpio android-sdk-libsparse-utils fastboot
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
