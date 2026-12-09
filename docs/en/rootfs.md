# Building the root filesystem

[简体中文](../zh/rootfs.md)

The SD card's second partition holds an ext4 image file, `root.img`, which the initramfs loop-mounts as the root. This page explains how to produce that image from scratch. For the boot partition, device tree and kernel, see [Boot from an SD card](boot-from-sd.md).

## What you need

| Item | Notes |
| --- | --- |
| Host | x86_64 Debian or Ubuntu, with root access |
| Tools | `mmdebstrap`, `qemu-user-static`, `binfmt-support`, `e2fsprogs`, `dosfstools` |
| Space | Several GiB for temporary files and for the image itself |
| Network | The first build downloads from a Debian mirror |

Install them:

```sh
sudo apt install mmdebstrap qemu-user-static binfmt-support e2fsprogs dosfstools
```

`qemu-user-static` runs the arm64 maintainer scripts on the x86 host; the kernel's binfmt handler picks up arm64 ELF binaries automatically once it is installed.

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
    --include=systemd,systemd-sysv,openssh-server,alsa-utils,iw,rfkill \
    bookworm /mnt/gs865-root
```

When it finishes the image holds a bootable Debian: `/sbin/init` comes from `systemd-sysv`. Swap the release name as needed (`bookworm` is Debian 12).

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
sudo cp -a /path/to/artifacts/modules/lib/modules/<kernel version> /mnt/gs865-root/lib/modules/
sudo depmod -b /mnt/gs865-root <kernel version>
```

The version must match the `Image` on the boot partition. "New kernel, old modules" has bitten this project repeatedly; it shows up as missing display, audio and network after boot.

## Firmware

Firmware goes into `/lib/firmware/` in the image. The files for Ethernet, Wi-Fi, GPU and audio are listed in [Boot from an SD card](boot-from-sd.md); board-specific blobs only come from the vendor software.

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

## Building or refreshing the internal UFS root

Installing an internal root still needs a Debian booted from an SD card first; flashing it
directly over fastboot may be explored later.

The internal root is a plain Debian 13 install on the UFS, not a loop-mounted image.
`rootfs/gs865-rootfs.sh` builds it or brings it up to date:

```sh
# refresh the running root: packages, board files, network configuration
sudo rootfs/gs865-rootfs.sh --apply --stage packages,payload,net \
     --wifi-ssid "<SSID>" --wifi-psk "<PSK>"

# check what is missing
sudo rootfs/gs865-rootfs.sh --apply --stage verify

# build into a fresh partition
sudo rootfs/gs865-rootfs.sh --target /dev/disk/by-partlabel/userdata --mkfs \
     --stage bootstrap,packages,config,payload,net
```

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

`rootfs/payload/` contains text only (scripts, units, drop-ins); firmware is installed
from `firmware-atheros` and `firmware-qcom-soc`, so the package stages need network access.

The boot partition that carries kernel and initramfs for this root is described in [Boot from the internal UFS](boot-from-ufs.md).
