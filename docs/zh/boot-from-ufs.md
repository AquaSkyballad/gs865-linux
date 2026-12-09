# 从内部 UFS 启动

[English](../en/boot-from-ufs.md)

开始之前，请确保你刷好了OpenABL。

很遗憾，目前要安装 UFS 根，仍需要先从 SD 启动一个 Debian。后续可能探索直接通过fastboot刷入的方法。

本机可以完全从内部 UFS 启动：内核、initramfs、设备树放在 UFS 上的一个 FAT 分区，
根文件系统是同一块 UFS 上的 ext4 分区。内核、设备树、模块与 `init-ufs` 版 initramfs
由[构建说明](build.md)产出。

## 布局

| 内容 | 位置 | 说明 |
| --- | --- | --- |
| 内核、initramfs、DTB | FAT16 分区，**4096 字节逻辑扇区** | 128 MiB 足够；本机用的是同尺寸的空闲分区 |
| 根文件系统 | UFS 上的 ext4 分区 | Debian arm64，见[根文件系统](rootfs.md) |
| 启动项 | FAT 分区里的 `extlinux/extlinux.conf` | 由 OpenABL 读取 |
| `/init` | initramfs 内部 | [`boot/init-ufs`](../../boot/init-ufs) |

扇区大小是关键：512 字节的 FAT 能被 OpenABL 枚举到，但会报 `no standard boot entries`。
所以格式化要带 `-S 4096`。

## 写启动分区

### 先确定是哪个分区

启动分区就是那个**一百多兆的 FAT 分区**，不要按分区号记：

```sh
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL /dev/sda
```

推荐使用 `vm-system_a`(128 MiB)。推荐直接写 PARTLABEL 路径，
分区号会随 GPT 变动：

```sh
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL /dev/disk/by-partlabel/vm-system_a
```

`--boot-mkfs`(或手工 `mkfs.vfat`)会**抹掉**这个分区，执行前请再看一眼上面两条输出。
脚本会拒绝整盘、拒绝小于 64 MiB 的目标，并在动手前打印它识别到的设备信息。

另外，initramfs 里写死的根分区 PARTUUID 必须与本机一致，否则会报
`UFS root partition (PARTUUID=…) not found`：

```sh
blkid -s PARTUUID -o value /dev/disk/by-partlabel/userdata   # 本机的根分区
grep -o 'UFS_UUID=[0-9a-f-]*' boot/init-ufs                  # init 里期望的值
```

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

ext4 根就是普通的 Debian arm64 安装；`rootfs/gs865-rootfs.sh` 可以新建或补齐。
注意 `/lib/modules` 要和 FAT 分区里的内核保持一致。

## 启动

重启进 OpenABL，选内部路线。默认 `BootSource=AUTO` 会优先尝试内部卷，所以插着 SD 卡也不影响结果。

## 排错

| 现象 | 原因 |
| --- | --- |
| `no standard boot entries` | FAT 按 512 字节扇区格式化，或缺 `extlinux/extlinux.conf` |
| `UFS root partition (PARTUUID=…) not found` | `boot/init-ufs` 里写的 PARTUUID 与本机不符 |
| 内核起来了但找不到根 | 根分区不是 ext4，或模块与内核不匹配 |
| 停在 OpenABL | FAT 分区里的文件碎片化，或写入中断；整块分区重写一遍 |
