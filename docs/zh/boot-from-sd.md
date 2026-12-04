# 从 SD 卡启动

[English](../en/boot-from-sd.md)

本指南说明让 GS865 从 SD 卡启动 Linux 需要准备哪些文件、补丁和板端服务。前提是设备已刷入 [OpenABL](flash-openABL.md)，并已按[构建指南](build.md)得到配套的内核与模块。

## 仓库里需要的文件

| 路径 | 作用 |
| --- | --- |
| [`board/gs865.dtsi`](../../board/gs865.dtsi) | 板级设备树片段：DSI0 四通道、固定面板、PMIC、默认关闭的外设总线 |
| [`kernel/base-commit`](../../kernel/base-commit) | 上游基线提交，构建脚本据此导出源码 |
| [`kernel/patches/series`](../../kernel/patches/series) | 补丁应用顺序 |
| [`kernel/patches/0001-panel-simple-gs865-fixed-dsi.patch`](../../kernel/patches/0001-panel-simple-gs865-fixed-dsi.patch) | 给 `panel-simple` 增加 GS865 的固定时序描述（默认 1080p60） |
| [`kernel/patches/0002-msm-dsi-clock-parents.patch`](../../kernel/patches/0002-msm-dsi-clock-parents.patch) | 暴露 DSI 时钟 mux 的父时钟；缺此补丁时重编后 HDMI 无信号 |
| [`kernel/patches/0003-asoc-sm8250-gs865-hdmi-audio.patch`](../../kernel/patches/0003-asoc-sm8250-gs865-hdmi-audio.patch) | HDMI 音频走主 MI2S |
| [`kernel/config/base.config`](../../kernel/config/base.config) | 基于 arm64 defconfig 的配置片段 |
| [`kernel/config/drivers.config`](../../kernel/config/drivers.config) | 追加的驱动配置片段 |
| [`boot/init`](../../boot/init) | initramfs 的 `/init`：等待 SD 枚举、挂载 `root.img`、切换根 |
| [`boot/extlinux/extlinux.conf`](../../boot/extlinux/extlinux.conf) | OpenABL 读取的启动项（内核、initramfs、设备树、cmdline） |
| [`scripts/build-kernel.sh`](../../scripts/build-kernel.sh) | 内核、模块、设备树构建 |
| [`scripts/build-initramfs.sh`](../../scripts/build-initramfs.sh) | 打包 initramfs |

补丁按 `series` 顺序应用在 `base-commit` 指定的上游版本上；本项目在 7.2 上也使用同一组显示与音频补丁。

## 构建产物

| 产物 | 来源 | 去向 |
| --- | --- | --- |
| `Image` | `scripts/build-kernel.sh` | SD 卡第一分区根目录 |
| `gs865.dtb` | 同上 | SD 卡第一分区根目录 |
| `initrd.gz` | `scripts/build-initramfs.sh` | SD 卡第一分区根目录 |
| `modules/lib/modules/<内核版本>/` | 同上（与 `Image` 同一次构建） | 根文件系统的 `/lib/modules/` |

内核与模块必须来自同一次构建，版本号不一致会在启动后丢掉显示、音频和网络驱动。

## SD 卡布局

分区或格式化前先备份 SD 卡，并保留设备原有的 Android 存储分区。

| 分区 | 格式 | 内容 |
| --- | --- | --- |
| 第一分区（启动） | FAT32，4 KiB 簇 | `Image`、`gs865.dtb`、`initrd.gz`、`extlinux/extlinux.conf` |
| 第二分区（根文件系统） | exFAT | `root.img`：包含 Debian arm64 的 ext4 文件系统镜像，制作见[制作根文件系统](rootfs.md) |

使用 MBR 分区表，并把 FAT32 分区标为活动分区。写入顺序有讲究：从空分区开始先写 `Image`，再写设备树、initramfs 和启动配置。卡上文本文件用 LF 换行；`extlinux.conf` 的文件名与字段大小写都要与仓库中的一致。

## 启动流程

1. OpenABL 从第一分区读 `extlinux/extlinux.conf`，加载 `Image`、`initrd.gz`、`gs865.dtb`，cmdline 为 `console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw`；
2. `root=/dev/ram0` 表示根先由 initramfs 提供，`boot/init` 在 initramfs 里运行；
3. `boot/init` 安装 BusyBox 命令，挂载 `proc`/`sys`/`dev`，最多等待 40 秒让 SD 控制器枚举出 `/dev/mmcblk0p2`；
4. 依次尝试把第二分区按 exFAT、ext4 挂载，再把其中的 `root.img` 以 loop 方式挂到 `/newroot`；第一分区作为 vfat 是后备路径；
5. 成功后把 `/dev`、`/proc`、`/sys` 和承载 `root.img` 的挂载点移入新根，执行 `switch_root` 启动 Debian。

任何一步失败都会打印 `GS865 init: ...` 并落到 shell，便于在串口上排查。

如果观察到设备的BOOT灯像心跳一样有规律的闪烁，就表明启动成功了。

## 疑难杂症

若发现设备启动失败，可尝试格式化SD BOOT分区后重新写入。

## 板端服务

仓库本身不含 systemd 单元；下面这些位于板端根文件系统，按需安装。它们是可选组件，缺少也能启动，但会缺少对应行为。

| 单元或路径 | 作用 | 是否必需 |
| --- | --- | --- |
| `gs865-rtc-restore.service` | 开机把 PM8150 RTC 的硬件计数恢复到系统时间，再交给 NTP | 建议：否则每次断电后时间跳变 |
| `systemd-timesyncd` | 联网后校正时间（Debian 自带，需保证在 RTC 恢复之后运行） | 建议 |

安装 RTC 服务后可用 `journalctl -b -u gs865-rtc-restore.service -u systemd-timesyncd -o short-monotonic` 与 `/sys/class/rtc/rtc0/since_epoch` 对照，确认恢复发生在 NTP 之前。

## 外设固件

把固件放进根文件系统的 `/lib/firmware/`。通用文件取自 Debian 固件包，板级文件取自厂商软件：

- 有线网络：`rtl_nic/rtl8168h-2.fw`（Debian `firmware-realtek`）。
- Wi-Fi：`ath11k/QCA6390/hw2.0/` 下的 `amss.bin`、`m3.bin` 及匹配的板级数据。
- GPU：`qcom/a650_sqe.fw`、`qcom/a650_gmu.bin`、`qcom/sm8250/a650_zap.mbn`。
- 音频：`qcom/sm8250/adsp.mbn`。

## HDMI 音频

GS865 通过主 I²S 向 HDMI 输出音频，48 kHz、16 位、双声道 PCM，不经 DisplayPort 混音器。HDMI 使用 MultiMedia2，3.5 mm 耳机继续使用 MultiMedia1。

用配套的设备树和模块启动后，用 `alsa-utils` 的 `amixer` 与 `aplay` 播放 48 kHz、16 位、双声道 WAV：

```sh
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' on
aplay -D hw:CARD=GS865WCD9385,DEV=1 stereo-48k-s16.wav
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' off
```

HDMI 路由需要手动打开，不会自动切换输出。

## 注意

- 保留 Android 存储分区；需要回 Android 时关机拔卡，再从 OpenABL 选择 Android 启动项。
- 换启动拓扑只改第一分区 `extlinux.conf` 的 `FDT` 一行，不改卡结构。
- 不要把内核直接 `cp` 进已有文件系统的空闲簇：这张卡上出现过哈希正确但 OpenABL 读不出来的情况，重新格式化后一次写入即正常。可用“格式化 + 写入 + 校验”一步到位的脚本，或每次重写前先清空启动分区。
