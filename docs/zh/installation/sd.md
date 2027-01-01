# 4. 制作 Debian 启动 SD 卡

[English](../../en/installation/sd.md)

接着第 3 节，在 **Linux 主机的 `gs865-linux` 仓库根目录**执行。启动文件和 Debian 都放在卡上，保留内部 Android 系统。首次使用请先完成[安装前准备和构建](../getting-started.md)。

## 4.1 准备 SD 启动文件

安装需要的工具。

```sh
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs dosfstools mtools cpio kmod
sudo apt install qemu-user qemu-user-binfmt # 原生 arm64 主机跳过这行
./build.sh sd --check-host
```

## 4.2 构建 Debian Server 和启动分区

以有 sudo 权限的普通用户运行。先将已有的 `build/sd/` 和 `build/initrd-init-sd.gz` 配套另存并移出输出路径。命令会准备内核和 BusyBox，创建根镜像与 SD initramfs，再打包并校验第一分区。不会写卡。

```sh
./build.sh sd --region cn
```

看到 `Server build complete: sd` 后继续。

> [!NOTE]
> 如需手动构建，见[配置和分步重试](../reference/linux/README.md#完整构建)

## 4.3 复核启动分区

构建已自动校验。写卡前可用同一套输入再次核对 `boot.fat32.img.sha256`、文件系统、四个文件的内容和连续簇链：

```sh
./build.sh sd-boot verify
```

启动卷包含 `Image`、`gs865.dtb`、SD 版 `initrd.gz` 和 `extlinux/extlinux.conf`。不要逐个覆盖卡上的文件，碎片可能导致 OpenABL 无法启动。

## 4.4 准备卡并启动

> [!CAUTION]
> 分区或格式化会破坏数据。先备份，核对读卡器、卡的容量和分区编号。`boot.fat32.img` **只能写入第一分区，不能写入整卡**，否则会覆盖分区表。不要将它当作普通文件复制。

用磁盘工具准备 MBR 分区表，逻辑扇区为 512 字节。第一分区从 1 MiB（LBA 2048）开始，设为活动分区，类型为 FAT32 LBA（0x0c），大小为 1 GiB（不是十进制 1 GB）。已有第一分区可以更大，多出的空间不会被启动卷使用。第二分区用剩余空间，格式化为 exFAT，确保可用空间大于根镜像的完整大小（默认 6 GiB）。

| 主机文件 | 操作 |
| --- | --- |
| `build/sd/boot.fat32.img` | 卸载第一分区，用磁盘工具的“恢复分区映像”功能按块写入该分区。镜像已含 FAT32（4 KiB 簇），不要再次格式化。 |
| `build/sd/root.img` | 挂载第二分区，作为普通文件复制到分区根目录，保留文件名 `root.img`。 |

两份镜像须使用同一套内核产物。等待写入完成，安全弹出，关机插卡。**第 5 节：[首次登录并核对启动介质](first-boot.md)。**
> [!NOTE]
> 受限于 OpenABL 并不能在 GS865 上正确处理 USB 设备，目前还不能在 OpenABL 阶段通过键盘调整启动设置。
