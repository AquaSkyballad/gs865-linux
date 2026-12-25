# 制作根文件系统

[English](../en/rootfs.md)

SD 卡第二分区里放的是一个 ext4 镜像文件 `root.img`，initramfs 会把它 loop 挂载为根。本文说明如何从零做出这个镜像。启动分区、设备树和内核的准备工作见[从 SD 卡启动](boot-from-sd.md)。

## 需要什么

| 项目 | 说明 |
| --- | --- |
| 主机 | x86_64 的 Debian 或 Ubuntu，需要 root 权限 |
| 工具 | `mmdebstrap`、arm64 用户态 QEMU 和 binfmt、`debian-archive-keyring`、`e2fsprogs`、`dosfstools`、`kmod` |
| 空间 | 临时目录和镜像本身各需数 GiB |
| 网络 | 首次构建需要能访问 Debian 镜像站 |

安装：

```sh
sudo apt install mmdebstrap debian-archive-keyring e2fsprogs dosfstools kmod
sudo apt install qemu-user qemu-user-binfmt
```

旧发行版可用 `qemu-user-static` 和 `binfmt-support` 替代第二条命令。构建前确认 `/proc/sys/fs/binfmt_misc/qemu-aarch64` 存在且已启用，否则 x86 主机不能执行 arm64 安装脚本。

## 选择 Debian 软件源

中国大陆构建使用清华大学 TUNA 镜像。`rootfs/gs865-rootfs.sh` 默认为 `--region cn`；海外主机或 GitHub Actions 可用 `--region global` 选择 Debian 官方源。`--mirror` 单独覆盖主源和更新源，`--security-mirror` 单独覆盖安全源。对应的环境变量为 `GS865_REGION`、`GS865_MIRROR`、`GS865_SECURITY_MIRROR`，命令行参数优先。

新建根系统时，`bootstrap` 使用主源，`config` 写入目标系统的 APT 配置。分阶段执行时，两次传入相同的选项。`--apply` 和单独的 `packages` 阶段使用系统已有的 APT 源，不会自动切换。可先用 `--dry-run` 查看选择：

```sh
rootfs/gs865-rootfs.sh --region cn --target /mnt/gs865-root --stage bootstrap,config --dry-run
```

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
    --include=systemd,systemd-sysv,udev,kmod,ca-certificates,openssh-server,alsa-utils,iw,rfkill \
    --include=firmware-atheros,firmware-qcom-soc,firmware-realtek \
    trixie /mnt/gs865-root \
    'deb https://mirrors.tuna.tsinghua.edu.cn/debian/ trixie main contrib non-free-firmware' \
    'deb https://mirrors.tuna.tsinghua.edu.cn/debian/ trixie-updates main contrib non-free-firmware' \
    'deb https://mirrors.tuna.tsinghua.edu.cn/debian-security/ trixie-security main contrib non-free-firmware'
```

示例使用 Debian 13 (`trixie`)。`systemd-sysv` 提供 `/sbin/init`，`udev` 负责通知 systemd 串口等设备已经就绪。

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
krel=$(cat build/kernel/build/include/config/kernel.release)
test -n "$krel" && mountpoint -q /mnt/gs865-root &&
    sudo mkdir -p /mnt/gs865-root/lib/modules &&
    sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" /mnt/gs865-root/lib/modules/ &&
    sudo depmod -b /mnt/gs865-root "$krel"
```

版本号必须与启动分区上的 `Image` 一致。如果出现"内核换了、模块没换"，表现为启动后没有显示、没有声音、没有网络。

## 固件

上面的三个 Debian 固件包会把文件装到镜像的 `/usr/lib/firmware/`（`/lib/firmware/` 指向同一目录）。文件清单见[外设固件](boot-from-sd.md#外设固件)。文件齐全不代表板级数据与设备匹配。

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

## 构建 UFS 根镜像（主机）

**首次登录：** 用 `rootfs/gs865-rootfs.sh` 新建的 UFS 系统（主机预制或板端安装）默认用户名为 `root`，初始密码为 `gs865`。USB 串口会自动以 `root` 登录，首次登录必须改密。若提示 `Current password:`，输入初始密码；若直接提示 `New password:`，输入新密码，再按提示确认。输入密码时屏幕不会回显。

如果在 `config` 阶段指定了 `--root-password` 或 `GS865_ROOTPW`，请使用自定义的初始密码。脚本允许 `root` 通过 SSH 使用密码登录，首次改密前请勿接入不可信网络。手工用 `mmdebstrap` 创建的 SD 根系统不使用这个默认密码。

这是在主机上预制 UFS 根的路线，与下节在板上直接安装二选一。先构建内核和模块，准备好静态 arm64 BusyBox。以下命令在仓库根目录执行。即使跳过了 SD 卡章节，也要先安装**构建主机**的依赖：

```sh
sudo apt update
sudo apt install debootstrap debian-archive-keyring gpgv ca-certificates openssl e2fsprogs kmod cpio gzip
# 仅 x86_64 主机需要；原生 arm64 主机跳过此行
sudo apt install qemu-user qemu-user-binfmt
./rootfs/gs865-rootfs.sh --check-host
```

预检通过后再创建镜像。如果 `chroot ... /bin/true` 报 `Exec format error`，检查 `/proc/sys/fs/binfmt_misc/qemu-aarch64` 是否启用且 `flags:` 含 `F`。只下载 arm64 BusyBox 或只安装交叉编译器不能让 x86_64 主机执行 arm64 程序。若提示无法校验 Release 签名，先补齐主机的 `debian-archive-keyring`，不要沿用未经验证的半成品。

以下命令只创建带 extents 的新 ext4 镜像，不覆盖已有文件或符号链接。如果上次失败，先确认镜像已卸载（`sudo losetup -j "$PWD/build/root.img"` 应无输出），再把失败的镜像改名保留。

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

`config` 从实际挂载的 ext4 读取 UUID，写入镜像的 `/etc/fstab` 和 `build/rootfs.uuid`。打包时再次从 `build/root.img` 读取 UUID。将 `root.img` 和 `initrd-init-ufs.gz` 配套保存。此步骤不刷机，也不改变 GPT。只更新内核时不要重新创建根镜像。

## 构建或补齐内部 UFS 上的根

按下方命令新装后，使用 `root` 登录，初始密码为 `gs865`，首次登录必须修改。`--apply` 不会重置现有密码。

以下流程从 SD 启动 Debian 后直接安装到 `userdata`，不使用预制根镜像。不要对已写入镜像的分区再运行 `--mkfs`。

内部根是直接装在 UFS 上的 Debian 13，不是 loop 镜像。以下命令在**从 SD 启动的板子**上执行。先按下节核对并备份 `userdata`，把仓库的 `rootfs/`、`build/kernel/artifacts/modules/` 和同次构建的 `build/kernel/build/include/config/kernel.release` 按原路径复制到板子。需要联网，安装环境须有支持 `trixie` 的 `debootstrap`、`debian-archive-keyring`、`openssl` 和 `kmod`。

**`--mkfs` 会清空目标分区。** 可先加 `--dry-run` 查看所选阶段；这只预览参数，不检查硬件或写入文件。实际安装成功后根分区保持挂载，另行装入模块，再做离线检查：

```sh
set -e
krel=$(cat build/kernel/build/include/config/kernel.release)
test -s "build/kernel/artifacts/modules/lib/modules/$krel/modules.dep"
sudo rootfs/gs865-rootfs.sh --region cn --target /dev/disk/by-partlabel/userdata --mkfs \
     --stage bootstrap,packages,config,payload,net
mountpoint -q build/rootfs-mnt
sudo mkdir -p build/rootfs-mnt/lib/modules
sudo cp -a "build/kernel/artifacts/modules/lib/modules/$krel" build/rootfs-mnt/lib/modules/
sudo depmod -b build/rootfs-mnt "$krel"
sudo rootfs/gs865-rootfs.sh --target build/rootfs-mnt --stage verify
sudo umount build/rootfs-mnt
```

`--mkfs` 会生成新的 ext4 UUID，`config` 将其写入目标 `/etc/fstab` 和板端 `build/rootfs.uuid`。将这个文件复制到构建主机的同一路径，确认 `build/` 下没有不相关的 `root.img`，再按[构建说明](build.md)重建 UFS initramfs。普通目录不是挂载点时，脚本不会把宿主机的 UUID 写入目标。

`--apply` 只操作**正在运行的系统**，从 SD 启动时不要用它安装 UFS。启动到目标系统后可用 `sudo rootfs/gs865-rootfs.sh --apply --stage verify` 检查运行状态。需要补装时先在现有 APT 源启用 `non-free-firmware`，再运行 `sudo rootfs/gs865-rootfs.sh --apply --stage packages,payload,net`，注意 `net` 会重启 NetworkManager。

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

`rootfs/payload/` 只提供脚本和服务配置。`verify` 按仓库内核配置检查 12 个未压缩的固件文件是否存在且非空，不验证设备能否加载它们。

这套根所需的内核与 initramfs 放在启动分区，写法见[从内部 UFS 启动](boot-from-ufs.md)。
