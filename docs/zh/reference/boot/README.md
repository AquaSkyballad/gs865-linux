# 启动链与存储布局

[English](../../../en/reference/boot/README.md)

OpenABL 是带图形启动菜单的 ABL(Android bootloader)替代品，刷入 `abl` 分区。它只负责引导和菜单：显示由 XBL 初始化，OpenABL 使用 XBL 提供的 GOP 绘制菜单，自身不含显示驱动。

> [!NOTE]
> **USB 键盘限制：** 在 GS865 上使用 OpenABL 1.2 时，无法用 USB 键盘打开菜单或切换启动项，默认设置为 `Boot source = Auto`。若出现 `Boot entries` 菜单，倒计时结束后会自动启动默认项。进入 Debian 后，USB 键盘可正常使用。

`Boot mode` 选择 Linux 或 Android；`Boot source` 选择允许读取的介质。`Auto` 优先内部卷。两条 Linux 路线都加载 [`extlinux.conf`](../../../../boot/extlinux/extlinux.conf) 指定的内核、设备树和 `initrd.gz`，之后由各自的 initramfs 挂载根系统。

## OpenABL 1.2

普通安装使用[上游预编译镜像](../../getting-started.md#22-下载并校验-openabl-12)。只有自行编译时才需要能运行 amd64 容器的 Docker。在主机上另建源码目录，固定使用 v1.2 和 `sm8250` 目标：

```sh
cd "$HOME" &&
    git clone --branch v1.2 --depth 1 https://github.com/OpenHandheldCollective/OpenABL.git &&
    cd OpenABL &&
    ./build.sh sm8250 &&
    sha256sum build/out/abl_signed-SM8250.elf
```

将输出与同一构建生成的 `build/out/abl_signed-SM8250.elf.sha256` 比对。此检查只针对本地产物，不保证与上游发布文件逐字节相同。

## UFS

OpenABL 找不到可用启动项或无法启动所选镜像时会进入 fastboot。控制权交给 Linux 后，根文件系统挂载失败由 initramfs 处理。

| 内容 | 位置 | 说明 |
| --- | --- | --- |
| 内核、initramfs、DTB | `vm-system_a`，128 MiB FAT16 | **4096 字节逻辑扇区** |
| 根文件系统 | `userdata`，ext4 | Debian arm64，见[根文件系统](../../installation/ufs.md#42-创建-debian-13-镜像) |
| 启动项 | FAT 分区里的 `extlinux/extlinux.conf` | 由 OpenABL 读取 |
| `/init` | initramfs 内部 | [`boot/init-ufs`](../../../../boot/init-ufs) |

扇区大小是关键：512 字节的 FAT 能被 OpenABL 枚举到，但会报 `no standard boot entries`。
所以格式化要带 `-S 4096`。

`boot/init-ufs` 只查找板载 UFS 控制器下 GPT 分区名为 `userdata`、ext4 UUID 匹配的分区。找不到或有多个匹配项时进入诊断 shell，不回落到 SD 或 USB。根文件系统 UUID 与 GPT 的 PARTUUID 是两个不同的值。

- UFS 版用 `blkid` 读取 `build/root.img` 的 UUID。该文件必须是裸 ext4 镜像，不是整盘镜像或 Android sparse 文件。若同时设置了 `GS865_ROOTFS_UUID`，它必须与镜像一致。
- 没有镜像时，优先使用 `GS865_ROOTFS_UUID`，否则读取 `build/rootfs.uuid`。两者都没有时构建会失败。构建成功后，UUID 会保存在 `build/rootfs.uuid` 和 initramfs 的 `/rootfs.uuid` 中。不要跨设备混用缓存。

从救援卡启动后，第一条命令读取已安装的根系统 UUID。第二条读取**实际启动卷上的** `initrd.gz`，在只读挂载的 `vm-system_a` 根目录执行。结果应非空且相同。

```sh
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
gzip -dc initrd.gz | cpio -i --quiet --to-stdout rootfs.uuid
```

## fastboot

[双镜像工具](../../../../scripts/fastboot-ufs.py)要求已解锁的 OpenABL 1.2（引导器模式）、双槽且当前槽为 `a`、4096 字节逻辑块、下载上限至少 512 MiB。`vm-system_a` 为 128 MiB，`userdata` 要能容纳展开后的根镜像。

`pack` 检查 ext4 UUID、`/etc/fstab` 和 initramfs 是否匹配，读回 FAT 文件，并把稀疏镜像展开后的 SHA256 与原始根镜像比较。`flash` 先擦除双槽 Android `boot`（各 96 MiB）和 `recovery`（各 100 MiB），再用 `-S 512M` 依次写 `userdata` 和 `vm-system_a`。`OKAY` 是引导器的写入响应，读回校验是独立操作。安装沿用[原有分区表](partitions.md)。

## SD 卡

1. OpenABL 从第一分区读 `extlinux/extlinux.conf`，加载 `Image`、`initrd.gz`、`gs865.dtb`，cmdline 为 `console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw`；
2. `root=/dev/ram0` 表示根先由 initramfs 提供，`boot/init-sd` 在 initramfs 里运行；
3. `boot/init-sd` 安装 BusyBox 命令，挂载 `proc`/`sys`/`dev`，最多等待 40 秒让 SD 控制器枚举出 `/dev/mmcblk0p2`；
4. 依次尝试把第二分区按 exFAT、ext4 挂载，再把其中的 `root.img` 以 loop 方式挂到 `/newroot`；第一分区作为 vfat 是后备路径；
5. 成功后把 `/dev`、`/proc`、`/sys` 和承载 `root.img` 的挂载点移入新根，执行 `switch_root` 启动 Debian。

任何一步失败都会打印 `GS865 init: ...` 并落到 shell，便于在串口上排查。
