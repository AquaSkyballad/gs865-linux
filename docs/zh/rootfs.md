# 制作根文件系统

[English](../en/rootfs.md)

SD 卡第二分区里放的是一个 ext4 镜像文件 `root.img`，initramfs 会把它 loop 挂载为根。本文说明如何从零做出这个镜像。启动分区、设备树和内核的准备工作见[从 SD 卡启动](boot-from-sd.md)。

## 需要什么

| 项目 | 说明 |
| --- | --- |
| 主机 | x86_64 的 Debian 或 Ubuntu，需要 root 权限 |
| 工具 | `mmdebstrap`、`qemu-user-static`、`binfmt-support`、`e2fsprogs`、`dosfstools` |
| 空间 | 临时目录和镜像本身各需数 GiB |
| 网络 | 首次构建需要能访问 Debian 镜像站 |

安装：

```sh
sudo apt install mmdebstrap qemu-user-static binfmt-support e2fsprogs dosfstools
```

`qemu-user-static` 负责在 x86 主机上执行 arm64 的安装脚本，装好后内核的 binfmt 会自动接管 arm64 ELF。

## 创建镜像

镜像大小按需要定，6 GiB 足够一套带桌面组件的 Debian；只跑命令行可以更小。创建后格式化：

```sh
truncate -s 6G root.img
mkfs.ext4 -L gs865-root root.img
```

挂到临时目录，准备往里装系统：

```sh
sudo mkdir -p /mnt/gs865-root
sudo mount -o loop root.img /mnt/gs865-root
```

## 安装 Debian arm64

用 `mmdebstrap` 直接装到挂载点，指定 arm64 架构和需要的组件：

```sh
sudo mmdebstrap --architectures=arm64 \
    --components=main,contrib,non-free-firmware \
    --include=systemd,systemd-sysv,openssh-server,alsa-utils,iw,rfkill \
    bookworm /mnt/gs865-root
```

装完后镜像里已经是可启动的 Debian：`/sbin/init` 由 `systemd-sysv` 提供。发行代号按需要替换（`bookworm` 为 Debian 12）。

也可以用官方的 Debian arm64 根文件系统压缩包解到挂载点，效果相同；关键是目标镜像里必须有 `/sbin/init` 和一套能用的 `systemd`。

## 基本配置

进入镜像做最少的配置：

```sh
sudo chroot /mnt/gs865-root /bin/bash
```

1. **串口控制台**：开机参数里有 `console=ttyMSM0,115200n8`，systemd 会自动在该控制台起 getty。若收不到登录提示，检查是否被 `systemd.mask` 或 `getty@ttyMSM0` 的覆盖配置关掉。
2. **root 密码或 SSH**：设置 `passwd`，或放入 SSH 公钥（`~/.ssh/authorized_keys`），否则只能靠串口。
3. **`/etc/fstab`**：根由 initramfs 挂载，`fstab` 里只需要 `proc`、`sysfs`、`devtmpfs` 之类的项，不要把 `/` 写成某个块设备。
4. **网络**：装好 `wpa_supplicant`/`iw` 或 NetworkManager 并写好配置；Wi-Fi 固件见[从 SD 卡启动](boot-from-sd.md)的外设固件一节。

退出 chroot 后继续。

## 装入内核模块

把同一次构建的模块目录放进镜像，并在镜像内生成依赖关系：

```sh
sudo cp -a /path/to/artifacts/modules/lib/modules/<内核版本> /mnt/gs865-root/lib/modules/
sudo depmod -b /mnt/gs865-root <内核版本>
```

版本号必须与启动分区上的 `Image` 一致。历史上多次出现"内核换了、模块没换"，表现为启动后没有显示、没有声音、没有网络。

## 固件

固件放在镜像的 `/lib/firmware/`。有线网口、Wi-Fi、GPU、音频各自需要的文件列在[从 SD 卡启动](boot-from-sd.md)里；板级固件只能从厂商软件取。

## 收尾

```sh
sudo umount /mnt/gs865-root
e2fsck -fn root.img
```

检查通过后，把 `root.img` 复制到 SD 卡第二分区（exFAT）的根目录，文件名保持 `root.img`。

## 注意

- **别用稀疏文件**：exFAT 不支持稀疏，复制时会写成实际大小的完整文件，卡上要留出足够空间。
- **镜像别做大再缩**：先按需要定大小；确实要缩就先 `e2fsck -f` 再 `resize2fs`，否则容易出错。
- **换内核只需替换模块目录**：`root.img` 本身不用重建，但要记得同步 `depmod`。
- **保留旧模块**：升级时不要立刻删除旧版本目录，出问题时可以配合旧 `Image` 回退。
