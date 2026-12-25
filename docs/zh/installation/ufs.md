# 从内部 UFS 启动

[English](../../en/installation/ufs.md)

先确认 GS865 已安装[OpenABL](openabl.md)。安装 Debian 有两条路线，**只选一条**：

- 不用 SD 卡：在 Linux 主机上制作镜像，用 fastboot 写入 `userdata` 和 `vm-system_a`。
- 从 SD 卡安装：在板上安装根系统，再写启动分区。已用 fastboot 安装的系统不要再执行这组命令。

**两条路线都会覆盖原系统和用户数据。** 先备份数据、两个目标分区及恢复所需的文件，准备好可用的 SD 救援系统或 9008 恢复工具。安装时保持供电稳定，不要改 GPT。

## 布局

| 内容 | 位置 | 说明 |
| --- | --- | --- |
| 内核、initramfs、DTB | `vm-system_a`，128 MiB FAT16 | **4096 字节逻辑扇区** |
| 根文件系统 | `userdata`，ext4 | Debian arm64，见[根文件系统](rootfs.md) |
| 启动项 | FAT 分区里的 `extlinux/extlinux.conf` | 由 OpenABL 读取 |
| `/init` | initramfs 内部 | [`boot/init-ufs`](../../../boot/init-ufs) |

扇区大小是关键：512 字节的 FAT 能被 OpenABL 枚举到，但会报 `no standard boot entries`。
所以格式化要带 `-S 4096`。

## 用 fastboot 安装（无需 SD 卡）

### 在主机上打包

先按[构建说明](build.md)准备内核、设备树、模块和静态 arm64 BusyBox，再完成[构建 UFS 根镜像（主机）](rootfs.md#构建-ufs-根镜像主机)。最后一步会生成配套的 `initrd-init-ufs.gz`。在仓库根目录执行：

```sh
sudo apt install python3 dosfstools mtools e2fsprogs util-linux cpio android-sdk-libsparse-utils fastboot
./scripts/fastboot-ufs.py pack
```

`pack` 不需要连接设备。它读取已卸载的 `build/root.img`、`build/initrd-init-ufs.gz`、`build/kernel/artifacts/` 下的 `Image` 和 `gs865.dtb`，以及仓库里的 `boot/extlinux/extlinux.conf`。它检查根分区的 ext4 UUID、`/etc/fstab` 和 initramfs 是否匹配，读回 FAT 文件，并把稀疏镜像展开后的 SHA256 与原始根镜像比较。

| `build/fastboot/` 中的文件 | 用途 |
| --- | --- |
| `gs865-rootfs.sparse.img` | 写入 `userdata` 的 Android Sparse 镜像，按展开后的大小检查容量 |
| `gs865-boot.img` | 写入 `vm-system_a` 的原始 FAT16 镜像 |
| `SHA256SUMS` | 这两个文件的校验和，不是签名 |

输出目录必须不存在。需要保留多组镜像时，每条命令都加相同的 `--images 目录`。只用可信来源的配套镜像和对应版本的仓库。不要把 `root.img`、压缩包或其他版本的启动镜像混入目录。可随时离线复查：

```sh
./scripts/fastboot-ufs.py verify
```

### 进入 OpenABL 并只读检查

只连接目标 GS865。开机时用 USB 键盘按住 Delete 进入 OpenABL 菜单；如果板上已在运行 Debian，也可以在**板端**执行：

```sh
sudo systemctl reboot --reboot-argument=bootloader
```

以下命令在**主机**的同一个终端执行。核对 `fastboot devices` 列出的唯一设备，运行 `read` 后输入第一列的序列号。`OpenABL` 是引导器名称，不能单凭这个值判断设备型号。

```sh
fastboot devices
read -r serial
./scripts/fastboot-ufs.py check --serial "$serial"
```

`check` 校验镜像并查询设备，不写分区。脚本只接受已解锁的 OpenABL 1.2 引导器 fastboot（不是 fastbootd）、双槽且当前为 `a`、逻辑块 4096 字节、单次下载上限至少 512 MiB。`vm-system_a` 必须为 128 MiB，`userdata` 必须能容纳展开后的根镜像。检查失败请停下核对，不要切槽或重建分区表。

### 确认并刷写

**这不是内核更新命令。** 只有在确认设备、备份和恢复方式后才执行：

```sh
./scripts/fastboot-ufs.py flash --serial "$serial"
```

在交互终端按提示输入 `FLASH`、一个空格和完整序列号。脚本使用 `-S 512M` 先写 `userdata`，成功后再核对设备并写 `vm-system_a`。写入时可能数分钟没有进度更新，不要拔线或断电。脚本不擦除其他分区，不改启动源，不自动重启。

两次写入不是一个原子操作。任何一步失败都应保留输出，停在 fastboot，不要启动不完整的系统。核对故障和备份后，重新写入完整的一对镜像或从救援环境恢复。`OKAY` 是引导器的写入响应，不是分区读回校验。

仅在两次写入都成功后执行下面的命令，然后直接跳到[启动](#启动)：

```sh
fastboot -s "$serial" reboot
```

## 从 SD 卡安装（板端）

先按[根文件系统](rootfs.md)中的板端流程将 Debian 安装到 `userdata`，再按[构建说明](build.md)用它的 ext4 UUID 制作 `init-ufs`。制作后不要重新格式化 `userdata`。

### 先确定是哪个分区

按分区名和容量识别启动分区，不要按分区号或现有文件系统类型判断：

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL /dev/sda
```

用 PARTLABEL 指定 `vm-system_a`，确认容量为 128 MiB：

```sh
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL /dev/disk/by-partlabel/vm-system_a
```

`--boot-mkfs`(或手工 `mkfs.vfat`)会**抹掉**这个分区，执行前请再看一眼上面两条输出。
脚本会拒绝整盘、拒绝小于 64 MiB 的目标，并在动手前打印它识别到的设备信息。

**写入前先核对 UUID。** 在从 SD 启动的板子上准备好 `gzip`、GNU `cpio` 和 `blkid`，把主机生成的启动文件按原路径复制过来。在板上执行以下命令，两行结果必须非空且相同，否则停止，按 `userdata` 的文件系统 UUID 重建 initramfs。这里不是 GPT 的 PARTUUID。

```sh
sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata
gzip -dc build/initrd-init-ufs.gz | cpio -i --quiet --to-stdout rootfs.uuid
```

`boot/init-ufs` 只查找板载 UFS 控制器下 GPT 分区名为 `userdata`、ext4 UUID 匹配的分区。找不到或有多个匹配项时进入诊断 shell，不回落到 SD 或 USB。下面两种写入方法二选一；脚本会在格式化启动分区前再次检查 UUID。

### 手工写

```sh
sudo mkfs.vfat -F 16 -S 4096 -n GS865UF /dev/disk/by-partlabel/vm-system_a
sudo mount /dev/disk/by-partlabel/vm-system_a /mnt

sudo install -m0644 build/kernel/artifacts/Image    /mnt/Image
sudo install -m0644 build/initrd-init-ufs.gz        /mnt/initrd.gz
sudo install -m0644 build/kernel/artifacts/gs865.dtb /mnt/gs865.dtb

sudo mkdir -p /mnt/extlinux
sudo tee /mnt/extlinux/extlinux.conf >/dev/null <<'EOF'
DEFAULT gs865
LABEL gs865
    LINUX Image
    INITRD initrd.gz
    FDT gs865.dtb
    APPEND console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw
EOF

sudo umount /mnt
```

也可以让 rootfs 脚本代做：

```sh
sudo rootfs/gs865-rootfs.sh --boot /dev/disk/by-partlabel/vm-system_a --boot-mkfs --stage boot
```

## 根文件系统

启动文件写好后无须再次安装根系统。确认 `/lib/modules` 的版本与 FAT 分区里的内核一致。

## 启动

OpenABL 的 `BootSource=AUTO` 优先尝试内部卷。如果启动源固定为 SD，请在 OpenABL 菜单选择内部启动或恢复 AUTO。按[首次启动](../getting-started.md#4-首次启动)完成登录，然后在板上核对根分区：

```sh
findmnt -n -o SOURCE,FSTYPE,UUID /
readlink -f /dev/disk/by-partlabel/userdata
```

根应来自第二条命令指向的分区，类型为 `ext4`，UUID 与 `verify` 输出或配套 initramfs 一致。`/dev/loop0` 表示仍在运行 SD 镜像。fastboot 安装后，文件系统保持镜像大小，不会自动扩展到整个分区。

## 排错

| 现象 | 原因 |
| --- | --- |
| `no standard boot entries` | FAT 按 512 字节扇区格式化，或缺 `extlinux/extlinux.conf` |
| `UFS userdata (ext4 UUID=…) not found` | 检查板载 UFS、GPT 分区名 `userdata` 和 ext4 UUID，按上面的命令比对实际启动镜像 |
| `ambiguous UFS userdata` | 板载 UFS 有多个匹配项，先核对分区和镜像来源 |
| 内核起来了但找不到根 | 根分区不是 ext4，或模块与内核不匹配 |
| 停在 OpenABL | FAT 分区里的文件碎片化，或写入中断；整块分区重写一遍 |
