# 从 SD 卡启动

[English](../en/boot-from-sd.md)

本指南说明让 GS865 从 SD 卡启动 Linux 需要准备哪些文件、补丁和板端服务。前提是设备已刷入 [OpenABL](flash-openABL.md)，并已按[构建指南](build.md)得到配套的内核与模块。

## 需要的文件

| 产物 | 来源 | 去向 |
| --- | --- | --- |
| `Image` | `scripts/build-kernel.sh` | SD 卡第一分区根目录 |
| `gs865.dtb` | 同上 | SD 卡第一分区根目录 |
| `initrd.gz` | `scripts/build-initramfs.sh` | SD 卡第一分区根目录 |
| `modules/lib/modules/<内核版本>/` | 同上(与 `Image` 同一次构建) | 根文件系统的 `/lib/modules/` |
| `root.img` | 见[制作根文件系统](rootfs.md) | SD 卡第二分区根目录 |

内核与模块必须来自同一次构建，版本号不一致会在启动后丢掉显示、音频和网络驱动。

## SD 卡布局

写入SD卡前需要分区/格式化，如果卡里面有文件请先备份。

使用 MBR 分区表，分两个区，第一个是FAT32格式的启动分区，第二个是exFAT格式的根分区，把 FAT32 分区标为活动分区。第一分区建议1GB，剩下的分给第二分区。

| 分区 | 格式 | 内容 |
| --- | --- | --- |
| 第一分区(启动) | FAT32，4 KiB 簇 | `Image`、`gs865.dtb`、`initrd.gz`、`extlinux/extlinux.conf` |
| 第二分区(根文件系统) | exFAT | `root.img`：包含 Debian arm64 的 ext4 文件系统镜像，制作见[制作根文件系统](rootfs.md) |

写入顺序有讲究：从空分区开始先写 `Image`，再写设备树、initramfs 和启动配置。卡上文本文件用 LF 换行；`extlinux.conf` 的文件名与字段大小写都要与仓库中构建得到的一致。

## 启动流程

1. OpenABL 从第一分区读 `extlinux/extlinux.conf`，加载 `Image`、`initrd.gz`、`gs865.dtb`，cmdline 为 `console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw`；
2. `root=/dev/ram0` 表示根先由 initramfs 提供，`boot/init-sd` 在 initramfs 里运行；
3. `boot/init-sd` 安装 BusyBox 命令，挂载 `proc`/`sys`/`dev`，最多等待 40 秒让 SD 控制器枚举出 `/dev/mmcblk0p2`；
4. 依次尝试把第二分区按 exFAT、ext4 挂载，再把其中的 `root.img` 以 loop 方式挂到 `/newroot`；第一分区作为 vfat 是后备路径；
5. 成功后把 `/dev`、`/proc`、`/sys` 和承载 `root.img` 的挂载点移入新根，执行 `switch_root` 启动 Debian。

任何一步失败都会打印 `GS865 init: ...` 并落到 shell，便于在串口上排查。

如果观察到设备的BOOT灯像心跳一样有规律的闪烁，就表明启动成功了。

## 疑难杂症

若发现设备启动失败，可尝试格式化SD BOOT分区后重新写入，因为OpenABL似乎不能很好的处理文件碎片(这也是前文对写入顺序要求的原因)。

## 板端服务

`rootfs/payload/` 提供 USB 串口、Wi-Fi、蓝牙和音频服务。手工制作 SD 根镜像时，`mmdebstrap` 不会安装这些服务。若要通过 USB 串口登录，先在 chroot 中用 `passwd` 设置密码，退出 chroot 后、卸载镜像前，在仓库根目录执行：

```sh
mountpoint -q /mnt/gs865-root &&
    sudo install -Dm755 rootfs/payload/usr/local/sbin/gs865-usb-gadget /mnt/gs865-root/usr/local/sbin/gs865-usb-gadget &&
    sudo install -Dm644 rootfs/payload/etc/systemd/system/gs865-usb-gadget.service /mnt/gs865-root/etc/systemd/system/gs865-usb-gadget.service &&
    sudo systemctl --root=/mnt/gs865-root enable gs865-usb-gadget.service serial-getty@ttyGS0.service
```

以下时间服务按需另装，不是启动前提。

| 单元或路径 | 作用 | 是否必需 |
| --- | --- | --- |
| `gs865-rtc-restore.service` | 开机把 PM8150 RTC 的硬件计数恢复到系统时间，再交给 NTP | 建议：否则每次断电后时间跳变 |
| `systemd-timesyncd` | 联网后校正时间(Debian 自带，需保证在 RTC 恢复之后运行) | 建议 |

安装 RTC 服务后可用 `journalctl -b -u gs865-rtc-restore.service -u systemd-timesyncd -o short-monotonic` 与 `/sys/class/rtc/rtc0/since_epoch` 对照，确认恢复发生在 NTP 之前。

## 外设固件

SD 和 UFS 使用同一份固件清单。Debian 13 的 `non-free-firmware` 组件提供 `firmware-atheros`、`firmware-qcom-soc` 和 `firmware-realtek`。以下路径相对于目标根的 `/lib/firmware/`：

- 有线网络：`rtl_nic/rtl8168h-2.fw`。
- Wi-Fi：`ath11k/QCA6390/hw2.0/` 下的 `amss.bin`、`m3.bin` 和 `board-2.bin`。板级数据须匹配设备。
- 蓝牙：`qca/htbtfw20.tlv`、`qca/htnv20.bin`。
- GPU：`qcom/a650_sqe.fw`、`qcom/a650_gmu.bin`、`qcom/sm8250/a650_zap.mbn`。
- 音频与计算 DSP：`qcom/sm8250/adsp.mbn`、`qcom/sm8250/cdsp.mbn`。
- Iris 视频编解码：`qcom/vpu/vpu20_p4.mbn`。

## 注意

- 保留 Android 存储分区；需要回 Android 时关机拔卡，再从 OpenABL 选择 Android 启动项。
- 换启动拓扑只改第一分区 `extlinux.conf` 的 `FDT` 一行，不改卡结构。
- 不要把内核直接 `cp` 进已有文件系统的空闲簇：有可能出现但 OpenABL 读不出来的情况，重新格式化后一次写入即正常。可用“格式化 + 写入 + 校验”一步到位的脚本，或每次重写前先清空启动分区。
