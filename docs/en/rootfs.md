# Building the root filesystem

[简体中文](../zh/rootfs.md)

The SD card's second partition holds an ext4 image file, `root.img`, which the initramfs loop-mounts as the root. This page explains how to produce that image from scratch. For the boot partition, device tree and kernel, see [Boot from an SD card](boot-from-sd.md).

## What you need

| Item | Notes |
| --- | --- |
| Host | x86_64 Debian or Ubuntu, with root access |
| Tools | `mmdebstrap`, arm64 user-mode QEMU and binfmt, `debian-archive-keyring`, `e2fsprogs`, `dosfstools`, `kmod` |
| Space | Several GiB for temporary files and for the image itself |
| Network | The first build downloads from a Debian mirror |

Install them:

```sh
sudo apt install mmdebstrap debian-archive-keyring e2fsprogs dosfstools kmod
sudo apt install qemu-user qemu-user-binfmt
```

On older distributions use `qemu-user-static` and `binfmt-support` instead of the second command. Check that `/proc/sys/fs/binfmt_misc/qemu-aarch64` exists and is enabled before building. The x86 host needs it to run arm64 package scripts.

## Choosing a Debian mirror

`rootfs/gs865-rootfs.sh` defaults to `--region cn` (Tsinghua University TUNA). The examples below use `--region global` (official Debian mirrors), also suitable for GitHub-hosted runners. `--mirror` overrides the main and updates mirror; `--security-mirror` overrides the security mirror independently. The corresponding environment variables are `GS865_REGION`, `GS865_MIRROR` and `GS865_SECURITY_MIRROR`. Command-line options take precedence.

For a new root, `bootstrap` uses the main mirror and `config` writes the target's APT sources. Pass the same options to both stages if you run them separately. `--apply` and a standalone `packages` stage use the existing APT sources. Preview the selection with `--dry-run`:

```sh
rootfs/gs865-rootfs.sh --region global --target /mnt/gs865-root --stage bootstrap,config --dry-run
```

## Creating the image

Pick the size you need; 6 GiB is enough for a Debian with desktop components, and a command-line only system needs less. Create and format it:

```sh
truncate -s 6G root.img
mkfs.ext4 -L gs865-root root.img
```

Mount it to install into:

```sh
sudo mkdir -p /mnt/gs865-root
sudo mount -o loop root.img /mnt/gs865-root
```

## Installing Debian arm64

`mmdebstrap` installs straight into the mount point; name the arm64 architecture and the components you want:

```sh
sudo mmdebstrap --architectures=arm64 \
    --components=main,contrib,non-free-firmware \
    --include=systemd,systemd-sysv,udev,kmod,ca-certificates,openssh-server,alsa-utils,iw,rfkill \
    --include=firmware-atheros,firmware-qcom-soc,firmware-realtek \
    trixie /mnt/gs865-root \
    'deb https://deb.debian.org/debian/ trixie main contrib non-free-firmware' \
    'deb https://deb.debian.org/debian/ trixie-updates main contrib non-free-firmware' \
    'deb https://security.debian.org/debian-security/ trixie-security main contrib non-free-firmware'
```

This example uses Debian 13 (`trixie`). `systemd-sysv` provides `/sbin/init`; `udev` tells systemd when devices such as the serial port are ready.

Unpacking the official Debian arm64 root filesystem tarball into the mount point works just as well; the image only needs `/sbin/init` and a working `systemd`.

## Minimal configuration

Enter the image:

```sh
sudo chroot /mnt/gs865-root /bin/bash
```

1. **Serial console**: the kernel command line carries `console=ttyMSM0,115200n8`, and systemd starts a getty on that console. If no login prompt appears, check that it was not masked or overridden for `getty@ttyMSM0`.
2. **root password or SSH**: run `passwd`, or install an SSH public key in `~/.ssh/authorized_keys`; otherwise the serial console is the only way in.
3. **`/etc/fstab`**: the initramfs mounts the root, so `fstab` only needs entries such as `proc`, `sysfs` and `devtmpfs`; do not point `/` at a block device.
4. **Networking**: install `wpa_supplicant`/`iw` or NetworkManager and write the configuration; Wi-Fi firmware is covered by the peripheral firmware section of [Boot from an SD card](boot-from-sd.md).

Leave the chroot when done.

## Installing the kernel modules

Copy the module tree from the same build into the image and regenerate the dependencies inside it:

```sh
krel=$(cat build/kernel/build/include/config/kernel.release)
test -n "$krel" && mountpoint -q /mnt/gs865-root &&
    sudo mkdir -p /mnt/gs865-root/lib/modules &&
    sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" /mnt/gs865-root/lib/modules/ &&
    sudo depmod -b /mnt/gs865-root "$krel"
```

The version must match the `Image` on the boot partition. "New kernel, old modules" has bitten this project repeatedly; it shows up as missing display, audio and network after boot.

## Firmware

The three Debian firmware packages above install files in `/usr/lib/firmware/` in the image (`/lib/firmware/` points to the same directory). See [Peripheral firmware](boot-from-sd.md#peripheral-firmware) for the list. File presence does not guarantee that the board data matches the device.

## Finishing up

```sh
sudo umount /mnt/gs865-root
e2fsck -fn root.img
```

Once the check passes, copy `root.img` to the root of the SD card's second partition (exFAT), keeping the file name.

## Caveats

- **Do not use a sparse file**: exFAT has no sparse support, so the copy becomes a full-size file; make sure the card has the room.
- **Do not grow then shrink**: size the image correctly from the start; if you must shrink, run `e2fsck -f` and then `resize2fs`, or expect trouble.
- **A kernel change only replaces the module tree**: `root.img` itself does not need rebuilding, but remember to run `depmod`.
- **Keep the old modules**: do not delete the previous version directory immediately; it lets you fall back together with the old `Image`.

## Building a UFS root image on the host

**First login:** A new UFS system built with `rootfs/gs865-rootfs.sh` on the host or installed on the board defaults to user `root` and initial password `gs865`. The USB serial console logs in as `root` automatically. You must change the password on first login. At `Current password:`, enter the initial password. If you see `New password:` straight away, enter a new password and confirm it when prompted. Passwords are not echoed.

If you set `--root-password` or `GS865_ROOTPW` during `config`, use that initial password instead. The script allows password-based SSH login as `root`. Keep the board off untrusted networks until you change the password. An SD root built manually with `mmdebstrap` does not use this default.

Choose this route or the on-board installation below, not both. First build the kernel and modules and prepare a static arm64 BusyBox. Run the commands from the repository root. Install the **host** dependencies even if you skipped the SD card instructions:

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs kmod cpio gzip
# x86_64 hosts only; skip this line on native arm64
sudo apt install qemu-user qemu-user-binfmt
./rootfs/gs865-rootfs.sh --check-host
```

Wait for the check to pass before creating an image. If `chroot ... /bin/true` returns `Exec format error`, check that `/proc/sys/fs/binfmt_misc/qemu-aarch64` is enabled and `flags:` contains `F`. Downloading arm64 BusyBox or installing a cross-compiler alone does not let an x86_64 host run arm64 programs. If Release signatures could not be verified, install `debian-archive-keyring` on the host and start with a fresh image.

The following commands create a new ext4 image with extents and refuse to overwrite an existing file or symlink. After a failed build, confirm that the image is detached (`sudo losetup -j "$PWD/build/root.img"` should print nothing) before renaming it for inspection.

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

`config` reads the mounted ext4 UUID and writes it to the image's `/etc/fstab` and `build/rootfs.uuid`. The initramfs builder reads it again from `build/root.img`. Keep `root.img` and `initrd-init-ufs.gz` together. This step does not flash the device or change its GPT. Do not recreate the root image for a kernel-only update.

## Building or refreshing the internal UFS root

A fresh installation using the commands below defaults to user `root` and initial password `gs865`. You must change it on first login. `--apply` does not reset the existing password.

This route installs directly to `userdata` from Debian booted from SD. It does not use a prebuilt image. Do not run `--mkfs` on a partition that already contains the desired image.

The internal root is a plain Debian 13 install on the UFS, not a loop-mounted image. Run these commands **on the board booted from SD**. Identify and back up `userdata` as described below. Copy `rootfs/`, `build/kernel/artifacts/modules/` and `build/kernel/build/include/config/kernel.release` from the same build to the board, preserving the directory layout. The installation environment needs network access, a `trixie`-capable `debootstrap`, `debian-archive-keyring`, `openssl` and `kmod`.

**`--mkfs` erases the target partition.** Add `--dry-run` to preview stage selection only, without checking hardware or writing files. The installer leaves the root mounted. Install the modules separately and check the result offline:

```sh
set -e
krel=$(cat build/kernel/build/include/config/kernel.release)
test -s "build/kernel/artifacts/modules/lib/modules/$krel/modules.dep"
sudo rootfs/gs865-rootfs.sh --region global --target /dev/disk/by-partlabel/userdata --mkfs \
     --stage bootstrap,packages,config,payload,net
mountpoint -q build/rootfs-mnt
sudo mkdir -p build/rootfs-mnt/lib/modules
sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" build/rootfs-mnt/lib/modules/
sudo depmod -b build/rootfs-mnt "$krel"
sudo rootfs/gs865-rootfs.sh --target build/rootfs-mnt --stage verify
sudo umount build/rootfs-mnt
```

`--mkfs` generates a new ext4 UUID. `config` records it in the target's `/etc/fstab` and in `build/rootfs.uuid` on the board. Copy this file to the same path on the build host, check that `build/` contains no unrelated `root.img`, then [rebuild the UFS initramfs](build.md). When the target is a plain directory rather than a mount point, the script does not use the host filesystem's UUID.

`--apply` acts on the **running system**. Do not use it from SD to install the UFS root. After booting the target, run `sudo rootfs/gs865-rootfs.sh --apply --stage verify` for runtime checks. To refresh an existing system, enable `non-free-firmware` in its APT sources first, then run `sudo rootfs/gs865-rootfs.sh --apply --stage packages,payload,net`. The `net` stage restarts NetworkManager.

### Which partition is the target

Identify it by size and PARTLABEL, not by a partition number you remember:

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL /dev/sda
```

On this board `userdata` is the only partition in the hundred-gigabyte range (it is
`/dev/sda20` here, label `gs865-ufs`); that is where the internal root lives.
Prefer the PARTLABEL path: numbers move when the GPT changes, partlabels do not.

```sh
findmnt -no SOURCE /          # SD boot gives /dev/loop0, UFS boot gives /dev/sdaN
blkid /dev/disk/by-partlabel/userdata
```

The script refuses a whole disk, the running root, and anything smaller than 4 GiB.
`--mkfs` still wipes the partition, so read the `lsblk` output once more before running it.

`rootfs/payload/` provides scripts and service configuration only. For the repository kernel, `verify` checks that 12 uncompressed firmware files exist and are nonempty. It does not test whether the hardware can load them.

The boot partition that carries kernel and initramfs for this root is described in [Boot from the internal UFS](boot-from-ufs.md).
