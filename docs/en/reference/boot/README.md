# Boot chain and storage layout

[简体中文](../../../zh/reference/boot/README.md)

OpenABL is a drop-in replacement for the ABL (Android bootloader) with a graphical boot menu, flashed to the `abl` partition. It only boots and draws: the display is initialised by XBL, and OpenABL renders its menu through the GOP that XBL provides. It carries no display driver of its own.

> [!NOTE]
> **USB keyboard limitation:** On the GS865, OpenABL 1.2 does not respond to a USB keyboard. You cannot use it to open the menu or change the boot entry. The default setting is `Boot source = Auto`. If the `Boot entries` menu appears, the default entry starts when the countdown ends. The keyboard works normally in Debian.

`Boot mode` chooses Linux or Android and `Boot source` selects the boot medium. `Auto` prefers internal volumes. Both Linux routes load the kernel, device tree and `initrd.gz` named in [`extlinux.conf`](../../../../boot/extlinux/extlinux.conf). The selected initramfs then mounts the root filesystem.

## OpenABL 1.2

For normal installation use the [upstream prebuilt image](../../getting-started.md#22-download-and-verify-openabl-12). Only a local build needs Docker with support for amd64 containers. Use a separate checkout on the host with tag v1.2 and the `sm8250` target:

```sh
cd "$HOME" &&
    git clone --branch v1.2 --depth 1 https://github.com/OpenHandheldCollective/OpenABL.git &&
    cd OpenABL &&
    ./build.sh sm8250 &&
    sha256sum build/out/abl_signed-SM8250.elf
```

Compare the output with `build/out/abl_signed-SM8250.elf.sha256` from the same build. This checks the local artifact only; it does not guarantee byte-for-byte identity with the upstream release.

## UFS

OpenABL enters fastboot if it finds no boot entry or cannot launch the selected image. After handoff to Linux, the initramfs handles root mount failures.

| Element | Where | Notes |
| --- | --- | --- |
| Kernel, initramfs, DTB | `vm-system_a`, 128 MiB FAT16 | **4096-byte logical sectors** |
| Root filesystem | `userdata`, ext4 | Debian arm64, see [root filesystem](../../installation/ufs.md#42-create-the-debian-13-image) |
| Boot entry | `extlinux/extlinux.conf` in the FAT partition | Read by OpenABL |
| `/init` | Inside the initramfs | [`boot/init-ufs`](../../../../boot/init-ufs) |

The sector size matters: with a 512-byte FAT, OpenABL enumerates the volume but reports
`no standard boot entries`. Format with `-S 4096`.

`boot/init-ufs` looks only for `userdata` on the onboard UFS controller with the matching ext4 UUID. No match or multiple matches open a diagnostic shell instead of falling back to SD or USB. The filesystem UUID differs from the GPT PARTUUID.

- For UFS, `blkid` reads the UUID from `build/root.img`. This must be a raw ext4 filesystem, not a whole disk or an Android sparse image. If `GS865_ROOTFS_UUID` is set, it must match the image.
- Without the image, the builder uses `GS865_ROOTFS_UUID` first, then `build/rootfs.uuid`. It fails if neither is available. A successful UFS build saves the UUID in `build/rootfs.uuid` and includes `/rootfs.uuid` in the initramfs. Keep the cached UUID with the matching root filesystem. Do not reuse it across devices.

From a rescue card, the first command reads the installed filesystem UUID. The second reads `initrd.gz` from the **actual boot volume**. Run it in the root of `vm-system_a` mounted read-only. Both values must be nonempty and equal.

```sh
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
gzip -dc initrd.gz | cpio -i --quiet --to-stdout rootfs.uuid
```

## Fastboot

The [paired image tool](../../../../scripts/fastboot-ufs.py) requires unlocked OpenABL 1.2 in bootloader fastboot, two slots with `a` active, 4096-byte logical blocks and a download limit of at least 512 MiB. `vm-system_a` must be 128 MiB. `userdata` must fit the expanded root image.

`pack` checks the ext4 UUID against `/etc/fstab` and the initramfs, reads back the FAT files and compares the SHA256 of the expanded sparse image with that of the raw root image. `flash` erases Android `boot` (96 MiB each) and `recovery` (100 MiB each) on both slots, then writes `userdata` and `vm-system_a` in that order with `-S 512M`. `OKAY` acknowledges a write. Readback is a separate operation. Installation retains the [existing partition table](partitions.md).

## SD card

1. OpenABL reads `extlinux/extlinux.conf` from the first partition and loads `Image`,
   `initrd.gz` and `gs865.dtb`, with the command line
   `console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw`;
2. `root=/dev/ram0` means the root comes from the initramfs first; `boot/init-sd` runs there;
3. `boot/init-sd` installs the BusyBox applets, mounts `proc`, `sys` and `dev`, and waits up to
   40 seconds for the SD controller to enumerate `/dev/mmcblk0p2`;
4. it tries the second partition as exFAT first, then ext4, and mounts `root.img` from it as a
   loop device on `/newroot`; the first partition, as vfat, is the fallback;
5. on success it moves `/dev`, `/proc`, `/sys` and the mount carrying `root.img` into the new
   root and runs `switch_root` to start Debian.

Any failure prints `GS865 init: ...` and drops to a shell, so the serial console can be used to
investigate.
