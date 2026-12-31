# 4. Install directly to UFS from a running SD system

[简体中文](../../zh/installation/ufs-from-sd.md)

This replaces the fastboot route when Debian is already running from an SD card. **It clears `boot_a`, `boot_b`, `recovery_a` and `recovery_b`, then overwrites `userdata` and `vm-system_a`.** To keep Android, or if you have already installed via fastboot, go to [First boot](first-boot.md) instead.

## 4.1 On the board: check the targets and backups

Complete the [backups](../getting-started.md). On the board booted from SD, check:

```sh
findmnt -no SOURCE /
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL,MOUNTPOINTS
```

The root should be `/dev/loopN`. Confirm OpenABL uses slot `a`. All six names must be unique on onboard UFS and all six partitions unmounted. Each `boot` must be 96 MiB, each `recovery` 100 MiB and `vm-system_a` 128 MiB. On the host, repeat section 1.6 to verify the original backup for this device, including all four Android images and `vm-system_a.img`. Identify partitions by name, as device numbers can change.

Complete the [shared build](../getting-started.md#3-build-linux-from-source) on the host. Copy `rootfs/`, `build/kernel/artifacts/modules/` and `build/kernel/build/include/config/kernel.release` from that build to the board, preserving their paths. Connect the board to the network and enter the directory containing `rootfs/` and `build/`.

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl kmod e2fsprogs dosfstools cpio gzip diffutils
./rootfs/gs865-rootfs.sh --check-host
```

## 4.2 On the board: install Debian

Use a `debootstrap` version that supports `trixie`.

> [!CAUTION]
> **Android and Recovery will no longer boot from either slot. All data on `userdata` will be lost.** Confirm the device, backups and recovery method. Run the entire block and type `ERASE AND FORMAT userdata` when prompted. The script zeroes and reads back all four partitions before formatting `userdata`. On failure, do not reboot or skip checks.

```sh
(
    set -eu
    findmnt -n -o SOURCE / | grep -Eq "^/dev/loop[0-9]+$"
    krel=$(cat build/kernel/build/include/config/kernel.release)
    test -s "build/kernel/artifacts/modules/lib/modules/$krel/modules.dep"
    sudo rootfs/gs865-rootfs.sh --region global --target /dev/disk/by-partlabel/userdata --mkfs --erase-android \
         --stage bootstrap,packages,config,payload,net
    mountpoint -q build/rootfs-mnt
    sudo mkdir -p build/rootfs-mnt/lib/modules
    sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" build/rootfs-mnt/lib/modules/
    sudo depmod -b build/rootfs-mnt "$krel"
    sudo rootfs/gs865-rootfs.sh --target build/rootfs-mnt --stage verify
    sudo umount build/rootfs-mnt
)
```

Once verification and unmounting succeed, read the new filesystem UUID:

```sh
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
```

## 4.3 On the host: prepare matching boot files

Work in the repository root. Move any unrelated `build/root.img` aside. Run the next line, paste the UUID printed on the board and press Enter.

```sh
read -r root_uuid
```

Build the startup image. `-f` replaces the existing output:

```sh
GS865_ROOTFS_UUID="$root_uuid" ./scripts/build-initramfs.sh -i init-ufs -f
```

Copy `build/initrd-init-ufs.gz`, `build/kernel/artifacts/Image` and `build/kernel/artifacts/gs865.dtb` to the board under the same paths.

## 4.4 On the board: write the boot partition

Check that `vm-system_a` is 128 MiB. The last two UUIDs must be nonempty and identical:

```sh
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL /dev/disk/by-partlabel/vm-system_a
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
gzip -dc build/initrd-init-ufs.gz | cpio -i --quiet --to-stdout rootfs.uuid
```

If the UUIDs differ, repeat only section 4.3, leaving `userdata` intact. When they match, run the following command.

> [!CAUTION]
> **`--boot-mkfs` erases `vm-system_a`.**

```sh
sudo rootfs/gs865-rootfs.sh --boot /dev/disk/by-partlabel/vm-system_a --boot-mkfs --stage boot
```

After success, shut down, remove the SD card and power on again. [Verify that Debian booted from internal UFS](first-boot.md).
