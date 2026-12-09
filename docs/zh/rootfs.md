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

装完后镜像里已经是可启动的 Debian：`/sbin/init` 由 `systemd-sysv` 提供。发行代号按需要替换(`bookworm` 为 Debian 12；`trixie` 为 Debian 13)。

也可以用官方的 Debian arm64 根文件系统压缩包解到挂载点，效果相同；关键是目标镜像里必须有 `/sbin/init` 和一套能用的 `systemd`。

## 基本配置

进入镜像做最少的配置：

```sh
sudo chroot /mnt/gs865-root /bin/bash
```

1. **串口控制台**：开机参数里有 `console=ttyMSM0,115200n8`，systemd 会自动在该控制台起 getty。若收不到登录提示，检查是否被 `systemd.mask` 或 `getty@ttyMSM0` 的覆盖配置关掉。
2. **root 密码或 SSH**：设置 `passwd`，或放入 SSH 公钥(`~/.ssh/authorized_keys`)，否则只能靠串口。
3. **`/etc/fstab`**：根由 initramfs 挂载，`fstab` 里只需要 `proc`、`sysfs`、`devtmpfs` 之类的项，不要把 `/` 写成某个块设备。
4. **网络**：装好 `wpa_supplicant`/`iw` 或 NetworkManager 并写好配置；Wi-Fi 固件见[从 SD 卡启动](boot-from-sd.md)的外设固件一节。

退出 chroot 后继续。

## 装入内核模块

把同一次构建的模块目录放进镜像，并在镜像内生成依赖关系：

```sh
sudo cp -a /path/to/artifacts/modules/lib/modules/<内核版本> /mnt/gs865-root/lib/modules/
sudo depmod -b /mnt/gs865-root <内核版本>
```

版本号必须与启动分区上的 `Image` 一致。如果出现"内核换了、模块没换"，表现为启动后没有显示、没有声音、没有网络。

## 固件

固件放在镜像的 `/lib/firmware/`。有线网口、Wi-Fi、GPU、音频各自需要的文件列在[从 SD 卡启动](boot-from-sd.md)里；板级固件只能从厂商ROM取。

## 收尾

```sh
sudo umount /mnt/gs865-root
e2fsck -fn root.img
```

检查通过后，把 `root.img` 复制到 SD 卡第二分区(exFAT)的根目录，文件名保持 `root.img`。

## 注意

- **别用稀疏文件**：exFAT 不支持稀疏，复制时会写成实际大小的完整文件，卡上要留出足够空间。
- **镜像别做大再缩**：先按需要定大小；确实要缩就先 `e2fsck -f` 再 `resize2fs`，否则容易出错。
- **换内核只需替换模块目录**：`root.img` 本身不用重建，但要记得同步 `depmod`。
- **保留旧模块**：升级时不要立刻删除旧版本目录，出问题时可以配合旧 `Image` 回退。

## 构建或补齐内部 UFS 上的根

目前要安装 UFS 根，仍需要先从 SD 启动一个 Debian。后续可能探索直接通过fastboot刷入的方法。

内部根是直接装在 UFS 上的 Debian 13，不是 loop 镜像。`rootfs/gs865-rootfs.sh` 负责构建或就地补齐：

```sh
# 补齐当前运行的根：软件包、板级文件、网络配置
sudo rootfs/gs865-rootfs.sh --apply --stage packages,payload,net \
     --wifi-ssid "<SSID>" --wifi-psk "<PSK>"

# 体检：缺什么列什么
sudo rootfs/gs865-rootfs.sh --apply --stage verify

# 往新分区里造一套(目标分区见下面的"怎么确定目标")
sudo rootfs/gs865-rootfs.sh --target /dev/disk/by-partlabel/userdata --mkfs \
     --stage bootstrap,packages,config,payload,net
```

### 怎么确定目标分区

先看整盘的分区表，按**大小**和 **PARTLABEL** 认：

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL /dev/sda
```

GS865 上 `userdata` 是唯一一个一百多 GB 的分区，内部根就装在这里。
稳妥写法是用 PARTLABEL 路径而不是分区号，GPT 改动后分区号会变、PARTLABEL 不会：

```sh
findmnt -no SOURCE /          # 先确认当前根：SD 启动是 /dev/loop0，UFS 启动是 /dev/sdaN
blkid /dev/disk/by-partlabel/userdata
```

脚本会自己拒绝这几种情况：目标不是分区(整盘)、目标就是当前运行的根、目标小于
4 GiB。即便如此，`--mkfs` 仍会**抹掉**目标分区，执行前请再确认一次 `lsblk` 的输出。

`rootfs/payload/` 里只有文本(脚本、unit、drop-in)；固件由 `firmware-atheros` 与
`firmware-qcom-soc` 提供，因此装包阶段需要网络。

这套根所需的内核与 initramfs 放在启动分区，写法见[从内部 UFS 启动](boot-from-ufs.md)。
