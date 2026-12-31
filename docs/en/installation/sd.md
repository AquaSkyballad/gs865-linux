# 4. Prepare a Debian boot card

[简体中文](../../zh/installation/sd.md)

Continue from section 3 in the **`gs865-linux` repository root on the Linux host**. Both Debian and the boot files go on the card, keeping the internal Android system. For a first installation, [complete the preparation and build](../getting-started.md) first.

## 4.1 Prepare the SD boot files

Skip the second line (QEMU) on native arm64 hosts.

```sh
sudo apt install mmdebstrap debian-archive-keyring e2fsprogs dosfstools kmod
sudo apt install qemu-user qemu-user-binfmt
./scripts/build-initramfs.sh -i init-sd
```

## 4.2 Create the Debian root image for the card

Run the block together. Set the `root` password when `passwd` prompts. The resulting `build/sd/root.img` includes matching modules and the USB serial service. The service logs in as `root` automatically, so connect the USB-C debug port only to a trusted host. Move any existing image of that name aside first.

```sh
(
    set -eu
    image=build/sd/root.img
    mkdir -p build/sd
    test ! -e "$image" && test ! -L "$image" || exit 1
    krel=$(cat build/kernel/build/include/config/kernel.release)
    test -s "build/kernel/artifacts/modules/lib/modules/$krel/modules.dep"
    truncate -s 6G "$image"
    mkfs.ext4 -L gs865-root "$image"
    mp=$(mktemp -d "$PWD/build/sd-root.XXXXXXXX")
    sudo mount -o loop "$image" "$mp"
    trap 'sudo umount "$mp" && rmdir "$mp"' EXIT
    sudo mmdebstrap --architectures=arm64 \
        --components=main,contrib,non-free-firmware \
        --include=systemd,systemd-sysv,udev,kmod,ca-certificates,openssh-server,alsa-utils,iw,rfkill,network-manager,sudo \
        --include=firmware-atheros,firmware-qcom-soc,firmware-realtek \
        trixie "$mp" \
        'deb https://deb.debian.org/debian/ trixie main contrib non-free-firmware' \
        'deb https://deb.debian.org/debian/ trixie-updates main contrib non-free-firmware' \
        'deb https://security.debian.org/debian-security/ trixie-security main contrib non-free-firmware'
    sudo chroot "$mp" passwd root
    sudo mkdir -p "$mp/lib/modules"
    sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" "$mp/lib/modules/"
    sudo depmod -b "$mp" "$krel"
    sudo install -Dm755 rootfs/payload/usr/local/sbin/gs865-usb-gadget "$mp/usr/local/sbin/gs865-usb-gadget"
    sudo install -Dm644 rootfs/payload/etc/systemd/system/gs865-usb-gadget.service "$mp/etc/systemd/system/gs865-usb-gadget.service"
    sudo systemctl --root="$mp" enable gs865-usb-gadget.service serial-getty@ttyGS0.service
    sudo umount "$mp"
    trap - EXIT
    rmdir "$mp"
    e2fsck -fn "$image"
)
```

Wait for `e2fsck` to pass before writing the card. This minimal system installs only the USB serial service from the repository. See [Linux support](../reference/linux/README.md) for the other board services.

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
