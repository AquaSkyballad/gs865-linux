# 按现象排查

[English](../../en/troubleshooting/README.md)

先找到停下来的步骤。需要重试时，从失败的那一步继续；不要用重新格式化来排查启动问题。

## 构建失败

| 看到的提示 | 处理方法 |
| --- | --- |
| `Build directory already exists` | 完整配置后编译中断，用 `./scripts/build-kernel.sh --incremental` 继续。改过补丁或配置时，先保存改动，再按[重新构建](../reference/linux/README.md#重新构建)操作。 |
| 找不到 `busybox-aarch64` | 按[构建说明](../getting-started.md#34-准备-busybox)解包 arm64 的 `busybox-static`，运行 `file build/busybox-aarch64` 核对架构和静态链接。 |
| `Exec format error` | x86 主机安装 `qemu-user qemu-user-binfmt`。检查 `/proc/sys/fs/binfmt_misc/qemu-aarch64` 已启用且 `flags:` 含 `F`，再跑 `./rootfs/gs865-rootfs.sh --check-host`。 |
| 无法校验 Release 签名 | 在主机补齐 `debian-archive-keyring` 和 `gpgv`，核对时间和镜像源，预检通过后用新镜像构建。 |
| 已有 `root.img` 或 `Output already exists` | `sudo losetup -j "$PWD/build/root.img"` 无输出时才能移动旧 UFS 镜像。只想另存一套打包文件，用 `--images` 指定新目录。 |
| `missing or empty firmware` | 核对目标系统的 `non-free-firmware` 源和[固件包、文件路径](../reference/firmware/README.md)。 |

## fastboot

- **`fastboot devices` 为空：** 确认已进引导器模式，改用 USB-A 转 USB-C 数据线直连调试口。后面板 BOOT 小孔进入的是 9008。若显示权限不足，先配置主机的 Android USB 设备访问权限。
- **`check` 拒绝目标：** 只连接一台 GS865，重新输入序列号。核对 [OpenABL 版本、槽位、下载限制和分区大小](../reference/boot/README.md#fastboot)。设备与要求不符时先停止写入，保留当前槽位和 GPT。
- **校验和或 UUID 不同：** 找回同一套启动和根镜像以及 `SHA256SUMS`，用配套仓库重新 `verify`。从源码构建时按[根镜像步骤](../installation/ufs.md#42-创建-debian-13-镜像)末尾的命令重建 `init-ufs`，重新打包到新目录。
- **写入进度暂停：** 一片可能耗时数分钟。保持供电和 USB 连接，等待命令返回。出现 `FAILED` 或中断时，保留输出，停在 fastboot，按[恢复步骤](../installation/recovery.md)处理。

## 开机没有菜单

OpenABL 可以直接引导系统。[GS865 上的 OpenABL 1.2 不响应 USB 键盘](../reference/boot/README.md)，按 Delete 无法打开菜单。若需从 Debian 进入 fastboot，在板上执行 `sudo systemctl reboot --reboot-argument=bootloader`。若主机能看到 fastboot 而屏幕无画面，换一台支持 4K 输入的显示器。厂商引导画面和 Linux 的 1080p60 使用不同的[输出时序](../reference/hardware/display.md)。

## 有菜单但进不了 Debian

| 现象 | 先检查什么 |
| --- | --- |
| 仍从 SD 卡或 Android 启动 | 按[首次启动](../installation/first-boot.md)检查插卡状态。`Auto` 优先读取内部卷，不能用 USB 键盘切换启动源。 |
| `no standard boot entries`、读不到 `initrd.gz` | 核对 `extlinux/extlinux.conf` 和文件名。UFS 检查[启动卷格式](../reference/boot/README.md)；SD 用 `./build.sh sd-boot verify` 检查启动镜像，并按[写卡说明](../installation/sd.md)恢复第一分区，避免逐文件覆盖产生碎片。 |
| `No bootable root.img found` | 检查 SD 第二分区根目录的 `root.img`，核对文件大小与主机一致，第一分区应使用 SD 版 `initrd.gz`。 |
| `UFS userdata ... not found` 或 `ambiguous UFS userdata` | 从救援卡启动，核对板载 UFS 只有一个 `userdata`，再比较[文件系统 UUID](../reference/boot/README.md#ufs)。 |
| `cannot mount the UFS root` | 从救援卡启动，确认 `userdata` 未挂载后用 `sudo e2fsck -fn /dev/disk/by-partlabel/userdata` 只读检查。发现错误先备份数据。 |
| 没有 USB 登录提示 | 等 Debian 启动后回车，检查新出现的 `ttyACM` 端口。通过 HDMI 控制台运行 `systemctl status gs865-usb-gadget.service`；手工制卡时核对[串口服务安装步骤](../installation/sd.md)。 |

## 登录后找不到外设

在板端用 `uname -r` 和 `ls /lib/modules` 核对模块版本。多种外设一起消失时，先找回和内核配套的模块。

- **没有 Wi-Fi 网卡：** `nmcli device status` 查看接口；用 `journalctl -b -u gs865-wifi-rebind.service` 检查[驱动绑定](../reference/linux/README.md#板级服务)。
- **蓝牙重启后要重新配对：** 核对 `bluetoothctl show` 中控制器地址是否稳定，用 `bluetoothctl devices Paired` 检查配对列表。[地址与配对记录](../reference/linux/README.md#板级服务)
- **HDMI 有画面但没声音：** 检查接收端音量，按[HDMI 播放步骤](../usage/README.md#hdmi)打开路由并检查 WAV 格式。
- **UFS 只显示 6 GiB：** fastboot 安装保留镜像容量。用 `df -h /` 与 `lsblk` 对照后，可[手动扩容](../usage/README.md#手动扩容-ufs-根文件系统)。
