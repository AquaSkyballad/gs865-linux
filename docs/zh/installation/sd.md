# 4. 制作 Debian 启动 SD 卡

[English](../../en/installation/sd.md)

接着第 3 节，在 **Linux 主机的 `gs865-linux` 仓库根目录**执行。启动文件和 Debian 都放在卡上，保留内部 Android 系统。首次使用请先完成[安装前准备和构建](../getting-started.md)。

## 4.1 准备 SD 启动文件

安装需要的工具。

```sh
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs dosfstools kmod
sudo apt install qemu-user qemu-user-binfmt # 原生 arm64 主机跳过这行
./build.sh rootfs --target sd --check-host && ./build.sh initramfs --target sd
```

## 4.2 制作卡上的 Debian 根镜像

以有 sudo 权限的普通用户运行。先另存已有的 `build/sd/root.img`。SD 和 UFS 使用相同的 Server 软件包、固件、音频路由和板级服务。

```sh
./build.sh rootfs --target sd --region cn
```

等 `e2fsck` 检查通过再写卡。初始密码和 SSH 设置见[首次登录](first-boot.md)。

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
