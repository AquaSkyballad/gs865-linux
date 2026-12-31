# 4. 制作 Debian 启动 SD 卡

[English](../../en/installation/sd.md)

接着第 3 节，在 **Linux 主机的 `gs865-linux` 仓库根目录**执行。启动文件和 Debian 都放在卡上，保留内部 Android 系统。首次使用请先完成[安装前准备和构建](../getting-started.md)。

## 4.1 准备 SD 启动文件

安装需要的工具。

```sh
sudo apt install mmdebstrap debian-archive-keyring e2fsprogs dosfstools kmod
sudo apt install qemu-user qemu-user-binfmt # 原生 arm64 主机跳过这行
./scripts/build-initramfs.sh -i init-sd
```

## 4.2 制作卡上的 Debian 根镜像

整段一起执行，按 `passwd` 提示给 `root` 设置密码。生成的 `build/sd/root.img` 已包含同次构建的模块和 USB 串口服务。服务会自动以 `root` 登录，只将 USB-C 调试口接到可信主机。已有同名镜像时先移走保留。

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
        'deb https://mirrors.tuna.tsinghua.edu.cn/debian/ trixie main contrib non-free-firmware' \
        'deb https://mirrors.tuna.tsinghua.edu.cn/debian/ trixie-updates main contrib non-free-firmware' \
        'deb https://mirrors.tuna.tsinghua.edu.cn/debian-security/ trixie-security main contrib non-free-firmware'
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

等 `e2fsck` 检查通过再写卡。这个精简系统只安装了仓库里的 USB 串口服务，其他板级服务见 [Linux 适配](../reference/linux/README.md)。

## 4.3 分区和格式化

> [!CAUTION]
> **格式化会清空 SD 卡，操作前务必先备份卡内文件。**

使用 MBR 分区表，分两个区。第一分区建议 1 GB，格式化为 FAT32 并标为活动分区。剩下的空间分给第二分区，格式化为 exFAT。

| 分区 | 格式 | 内容 |
| --- | --- | --- |
| 第一分区(启动) | FAT32，4 KiB 簇 | `Image`、`gs865.dtb`、`initrd.gz`、`extlinux/extlinux.conf` |
| 第二分区（根文件系统） | exFAT | `root.img`，预留至少 6 GiB |

从空的第一分区开始。卡上文本文件用 LF 换行；`extlinux.conf` 的文件名与字段大小写都要与仓库中构建得到的一致。

## 4.4 复制文件并启动

按下表顺序把文件复制到卡上，第一分区的 `extlinux/` 目录需要新建。

| 主机文件 | 卡上位置 |
| --- | --- |
| `build/kernel/artifacts/Image` | 第一分区 `/Image` |
| `build/kernel/artifacts/gs865.dtb` | 第一分区 `/gs865.dtb` |
| `build/initrd-init-sd.gz` | 第一分区 `/initrd.gz`（改名） |
| `boot/extlinux/extlinux.conf` | 第一分区 `/extlinux/extlinux.conf` |
| `build/sd/root.img` | 第二分区 `/root.img` |

等写入完成，安全弹出，关机插卡。**第 5 节：[首次登录并核对启动介质](first-boot.md)。** 要保留 Android，请勿继续安装到 UFS。
> [!NOTE]
> 受限于 OpenABL 并不能在 GS865 上正确处理 USB 设备，目前还不能在 OpenABL 阶段通过键盘调整启动设置。
