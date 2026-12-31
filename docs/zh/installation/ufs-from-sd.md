# 4. 从 SD 系统直接安装到 UFS

[English](../../en/installation/ufs-from-sd.md)

这是 fastboot 的替代方法，适用于已从 SD 卡启动 Debian 的 GS865。**先清除 `boot_a`、`boot_b`、`recovery_a`、`recovery_b`，再覆盖 `userdata` 和 `vm-system_a`。** 要保留 Android，或已经用 fastboot 装好 Debian，直接去[首次启动](first-boot.md)。

## 4.1 板端：确认目标和备份

完成[备份](../getting-started.md)。在从 SD 卡启动的板子上检查：

```sh
findmnt -no SOURCE /
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL,MOUNTPOINTS
```

根应来自 `/dev/loopN`。确认 OpenABL 使用槽 `a`，板载 UFS 上这六个分区名称唯一且均未挂载。两个 `boot` 各 96 MiB，两个 `recovery` 各 100 MiB，`vm-system_a` 为 128 MiB。在主机按第 1.6 节重新校验该设备的原厂备份，确认四个 Android 镜像和 `vm-system_a.img` 齐全。按分区名识别，设备编号会变。

在主机上完成[共同构建步骤](../getting-started.md#3-从源码构建-linux)。把仓库的 `rootfs/`、`build/kernel/artifacts/modules/` 和同次构建的 `build/kernel/build/include/config/kernel.release` 按原路径复制到板子。板端联网后进入包含 `rootfs/` 和 `build/` 的目录。

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl kmod e2fsprogs dosfstools cpio gzip diffutils
./rootfs/gs865-rootfs.sh --check-host
```

## 4.2 板端：安装 Debian

使用支持 `trixie` 的 `debootstrap`。

> [!CAUTION]
> **双槽 Android 和 Recovery 都将无法启动，`userdata` 上的数据将丢失。** 核对设备、备份和救援方式后，整段执行，在提示时输入 `ERASE AND FORMAT userdata`。脚本先逐区清零并读回比对，全部通过后才格式化 `userdata`。出错时不要重启或跳过检查。

```sh
(
    set -eu
    findmnt -n -o SOURCE / | grep -Eq "^/dev/loop[0-9]+$"
    krel=$(cat build/kernel/build/include/config/kernel.release)
    test -s "build/kernel/artifacts/modules/lib/modules/$krel/modules.dep"
    sudo rootfs/gs865-rootfs.sh --region cn --target /dev/disk/by-partlabel/userdata --mkfs --erase-android \
         --stage bootstrap,packages,config,payload,net
    mountpoint -q build/rootfs-mnt
    sudo mkdir -p build/rootfs-mnt/lib/modules
    sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" build/rootfs-mnt/lib/modules/
    sudo depmod -b build/rootfs-mnt "$krel"
    sudo rootfs/gs865-rootfs.sh --target build/rootfs-mnt --stage verify
    sudo umount build/rootfs-mnt
)
```

检查通过并卸载后，读取新系统的 UUID：

```sh
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
```

## 4.3 主机：制作配套的启动文件

在主机的仓库根目录操作。若有其他系统的 `build/root.img`，先移走保存。执行下一行后，粘贴板端刚打印的 UUID，按回车。

```sh
read -r root_uuid
```

生成启动文件，`-f` 替换同名产物：

```sh
GS865_ROOTFS_UUID="$root_uuid" ./scripts/build-initramfs.sh -i init-ufs -f
```

将 `build/initrd-init-ufs.gz`、`build/kernel/artifacts/Image` 和 `build/kernel/artifacts/gs865.dtb` 按原路径复制到板端。

## 4.4 板端：写入启动分区

先核对 `vm-system_a` 为 128 MiB，后两行 UUID 必须非空且相同：

```sh
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL /dev/disk/by-partlabel/vm-system_a
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
gzip -dc build/initrd-init-ufs.gz | cpio -i --quiet --to-stdout rootfs.uuid
```

如果 UUID 不同，只需重做第 4.3 节，保留 `userdata`。确认一致后执行下面的命令，

> [!CAUTION]
> **`--boot-mkfs` 将清空 `vm-system_a`**。

```sh
sudo rootfs/gs865-rootfs.sh --boot /dev/disk/by-partlabel/vm-system_a --boot-mkfs --stage boot
```

成功后关机，取出 SD 卡，再上电，按[首次启动](first-boot.md)核对是否从内部 UFS 启动。
