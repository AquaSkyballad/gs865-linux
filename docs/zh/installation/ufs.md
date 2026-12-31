# 4. 用 fastboot 安装到内部 UFS

[English](../../en/installation/ufs.md)

接着第 3 节，在 **主机的 `gs865-linux` 仓库根目录**执行。仅 4.4 节中从 Debian 重启到引导器的命令在板端执行。

> [!CAUTION]
> 这条路线替换内部系统和用户数据。要保留 Android，改用[启动 SD 卡](sd.md)。还没有检查设备、备份和构建内核时，从[安装指南第 1 节](../getting-started.md)开始。

## 4.1 检查主机环境

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs kmod cpio gzip
sudo apt install qemu-user qemu-user-binfmt # 仅 x86_64 主机需要；原生 arm64 主机跳过此行
./rootfs/gs865-rootfs.sh --check-host
```

看到 `bootstrap prerequisites found` 后再创建镜像。遇到 `Exec format error` 或签名检查失败，先[修复主机环境](../troubleshooting/README.md#构建失败)。

## 4.2 创建 Debian 13 镜像

> [!TIP]
> 示例使用清华大学 TUNA 镜像。海外主机把 `--region cn` 换成 `--region global` 使用 Debian 官方源。[自定义软件源](../reference/linux/README.md#debian-软件源)

下面整段一起执行。它会创建 6 GiB 的 `build/root.img`，遇到同名文件或符号链接就退出。最后的 `-f` 会替换 `build/initrd-init-ufs.gz`。需要保留已有镜像时，先将整套文件移到别处。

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
    sudo rootfs/gs865-rootfs.sh --region cn --target "$mp" --stage bootstrap,packages,config,payload,net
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

检查输出中有 `health check passed` 和 `Initramfs:`。将 `build/root.img`、`build/rootfs.uuid` 与 `build/initrd-init-ufs.gz` 配套保存，镜像保持卸载状态。

> [!NOTE]
> `build/root.img` 是稀疏文件，这意味着它并不会实际占用 6GB 磁盘空间，它的实际大小取决于镜像内部的文件大小。一般来说 `build/root.img` 实际大小不超过 2GB。

## 4.3 打包并校验

`pack` 不需要连接设备。确认 `build/root.img` 已卸载，`build/fastboot/` 尚不存在。需要保留多组镜像时，每条脚本命令都加相同的 `--images 目录`。

```sh
sudo apt install python3 dosfstools mtools e2fsprogs util-linux cpio android-sdk-libsparse-utils fastboot
./scripts/fastboot-ufs.py pack &&
    ./scripts/fastboot-ufs.py verify
```

| `build/fastboot/` 中的文件 | 用途 |
| --- | --- |
| `gs865-rootfs.sparse.img` | 写入 `userdata` 的 Android Sparse 镜像，按展开后的大小检查容量 |
| `gs865-boot.img` | 写入 `vm-system_a` 的原始 FAT16 镜像 |
| `SHA256SUMS` | 这两个文件的校验和，不是签名 |

看到 `Image pair OK`，记下后面的 UUID，首次登录时用它核对根分区。保留同一目录的两个镜像和校验文件，使用打包时的仓库版本。

## 4.4 进入 fastboot

只连接目标 GS865。先按[安装指南第 2 节](../getting-started.md)确认已刷入 OpenABL 1.2（`product: OpenABL`、`version-bootloader: 1.2`）。默认情况下，OpenABL 可以引导原厂 Android。若设备已在 fastboot 模式，直接进入第 4.5 节。

**从原厂 Android 进入 fastboot：** 开启 USB 调试并授权主机后，在**主机**上执行：

```sh
adb reboot bootloader
```

**从 Debian 进入 fastboot：** 在**板端**执行：

```sh
sudo systemctl reboot --reboot-argument=bootloader
```

## 4.5 只读检查设备

以下命令在**主机**的同一个终端执行。先列出设备：

```sh
fastboot devices
```

只应列出目标设备。执行下一行，输入第一列的完整序列号并按回车：

```sh
read -r serial
```

核对设备和镜像：

```sh
./scripts/fastboot-ufs.py check --serial "$serial"
```

看到 `Preflight passed`，核对显示的序列号。脚本要求已解锁的 OpenABL 1.2、双槽且当前槽为 `a`。[检查失败时](../troubleshooting/README.md#fastboot)先解决提示的问题，保留原槽位和分区表。

## 4.6 确认并刷写

> [!CAUTION]
> **先清除 `boot_a`、`boot_b`、`recovery_a`、`recovery_b`，再覆盖 `userdata` 和 `vm-system_a`。Android 和用户数据将丢失。** 在主机上按[第 1.6 节](../getting-started.md)重新校验目标设备的原厂备份，确认含这四个分区和 `vm-system_a` 的镜像，并备好[恢复工具](recovery.md)。只更新内核时跳过这一步。

```sh
./scripts/fastboot-ufs.py flash --serial "$serial"
```

在交互终端按提示输入 `ERASE AND FLASH`、一个空格和完整序列号。脚本每次操作前都核对设备和分区大小。四次擦除都收到 `OKAY` 后才写 `userdata`，最后写 `vm-system_a`。不改动 `super` 或分区布局。写入时可能数分钟没有进度更新，耐心等待，保持 USB 和供电连接。

**只有看到 `Four erases and both writes acknowledged` 才重启。** 单个 `OKAY` 只确认一次操作。任何一步失败，保留输出，停在 fastboot，按[恢复步骤](recovery.md)处理。

```sh
fastboot -s "$serial" reboot
```

脚本保留 OpenABL 的启动源设置。**第 5 节：[首次启动、改密并核对 UFS](first-boot.md)。**
