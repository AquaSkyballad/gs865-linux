# Linux 适配

[English](../../../en/reference/linux/README.md)

## 板级服务

SD 和 UFS 共用一套 Debian Server 软件包和[板级文件](../../../../rootfs/payload/)，均包含 ALSA、PipeWire、WirePlumber 和 BlueZ。默认主机名 `gs865`，时区 `UTC`，语言环境 `C.UTF-8`，不配置交换空间。保留 SMART 工具和 `unattended-upgrades`，默认关闭 SMART 守护进程和自动升级。

| systemd 服务 | 作用 |
| --- | --- |
| `gs865-usb-gadget` | Type-C 口作为设备接入主机，导出 USB 串口 `ttyGS0`，由 `serial-getty` 自动登录 `root`。与 [1.8 V 调试串口](../hardware/serial.md)相互独立。 |
| `gs865-wifi-rebind` | 挂载真实根后，若无线设备仍未绑定，尝试交给 `ath11k_pci`。 |
| `gs865-bt-address` | 在 BlueZ 启动前从 UFS `persist` 读取 `quec_bt_mac` 设置蓝牙地址。 |
| `gs865-rtc-anchor` | 网络校时后保存 UTC 和 [RTC 计数](../hardware/power.md#rtc)，启动时在 `systemd-timesyncd` 之前恢复系统时间，不写硬件 RTC。 |
| `gs865-audio` | 初始化 WCD9385 音频路由。HDMI 需要[手动打开输出](../../usage/README.md#hdmi)。 |

GS865 通过主 I²S 向 HDMI 输出音频，48 kHz、16 位、双声道 PCM，不经 DisplayPort 混音器。HDMI 使用 MultiMedia2，3.5 mm 耳机使用 MultiMedia1。

## 构建配置与缓存

[build.conf](../../../../build.conf) 设置区域、并行任务数、交叉工具链前缀和 Debian 发行版，[sources.conf](../../../../sources.conf) 设置 Linux 仓库和各区域的 Debian 软件源。只把要覆盖的节和键写入同目录下由 Git 忽略的 `local.conf`。优先级为命令行参数、环境变量、本地配置、默认配置。用 `./build.sh config` 查看结果。配置按 INI 数据解析，不执行 Shell 命令。

`./build.sh fetch` 准备 Linux 源码与 BusyBox，加 `--offline` 只用本地资源，不包含 Debian 根文件系统。Linux 缓存在 `build/cache/linux.git`；可用 `GS865_LINUX_REPO` 或 `--linux-repo /path/to/linux` 指定只读本地仓库，仍以 `kernel/base-commit` 固定提交。BusyBox 软件包按发行版缓存在 `build/cache/busybox/`。SD 和 UFS 示例共用 `build/cache/apt/<suite>-arm64/` 缓存 arm64 Debian 软件包，更新软件包索引仍需联网。此缓存不随镜像发布。

### 完整构建

`./build.sh sd --region cn` 和 `./build.sh ufs --region cn` 分别创建一套新镜像。加 `--dry-run` 预览配置和输出路径，或加 `--check-host` 只查所选目标的依赖。用 `--jobs 8` 限制首次编译并行度。完整构建需要联网，不接受清理、覆盖或刷写参数。

已有的内核产物会整套校验并复用，不自动重编。清单不能证明产物来自当前源码；更改设备树、补丁或配置后先按下文单独重建。已有目标输出时完整构建会停止。分步构建时先按安装指南 3.3、3.4 准备内核和 BusyBox，然后按下表执行。重试时从失败步骤开始，不重建已通过检查的根镜像，打包前确保目标打包文件不存在。

| 步骤 | SD | UFS |
| --- | --- | --- |
| 根镜像 | `./build.sh rootfs --target sd --region cn` | `./build.sh rootfs --target ufs --region cn` |
| initramfs | `./build.sh initramfs --target sd` | `./build.sh initramfs --target ufs` |
| 打包 | `./build.sh sd-boot pack` | `./scripts/fastboot-ufs.py pack` |
| 校验 | `./build.sh sd-boot verify` | `./scripts/fastboot-ufs.py verify` |

### 根镜像

两个目标共用 debootstrap 和 Server 配置脚本。`./build.sh rootfs --target sd` 生成通过 loop 挂载的 `build/sd/root.img`；`--target ufs` 生成原生 ext4 启动所需的 `build/root.img` 与 `build/rootfs.uuid`。两条路线均先校验内核产物、安装模块，卸载后用 `e2fsck` 检查，不刷写设备。加 `--dry-run` 可预览配置，`--check-host` 可检查主机依赖。初始大小默认为 6G，可用 `local.conf` 的 `[rootfs]` 节中的 `image_size`、环境变量 `GS865_IMAGE_SIZE` 或 `--image-size 8G` 调整。目标介质需容纳完整镜像。

## Debian 软件源

中国大陆构建使用清华大学 TUNA 镜像。`rootfs/gs865-rootfs.sh` 默认为 `--region cn`；海外主机或 GitHub Actions 可用 `--region global` 选择 Debian 官方源。`--mirror` 单独覆盖主源和更新源，`--security-mirror` 单独覆盖安全源。对应的环境变量为 `GS865_REGION`、`GS865_MIRROR`、`GS865_SECURITY_MIRROR`，命令行参数优先。

新建根系统时，`bootstrap` 使用主源，`config` 写入目标系统的 APT 配置。分阶段执行时，两次传入相同的选项。`--apply` 和单独的 `packages` 阶段使用系统已有的 APT 源，不会自动切换。可先用 `--dry-run` 查看选择：

```sh
rootfs/gs865-rootfs.sh --region cn --target /mnt/gs865-root --stage bootstrap,config --dry-run
```

## 内核与设备树

脚本依次做这些事：

1. 把 `kernel/base-commit` 指定的提交导出到 `build/kernel/linux`，不动 clone；
2. 按 [`kernel/patches/series`](../../../../kernel/patches/series) 的顺序打显示与音频补丁；
3. 从 arm64 defconfig 出发，合并 [`kernel/config/base.config`](../../../../kernel/config/base.config) 与
   [`kernel/config/drivers.config`](../../../../kernel/config/drivers.config)，并逐项校验配置真的落地；
4. 用上游 QRB5165 RB5 设备树加 [`board/gs865.dtsi`](../../../../board/gs865.dtsi) 编出 `gs865.dtb`；
5. 编 `Image` 与模块，装到 `artifacts/modules/`，并跑 `depmod`。

`JOBS` 控制并行度，`CROSS_COMPILE` 默认 `aarch64-linux-gnu-`：

```sh
JOBS=8 CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh
```

内核版本由脚本传入的 `LOCALVERSION=-gs865` 决定，且关闭了 `CONFIG_LOCALVERSION_AUTO`，
所以读作 `<上游版本>-gs865`(当前 v7.2 基线是 `7.2.0-gs865`)，不会带构建时间、`git`
哈希或功能后缀。换内核版本时名字自己会变，脚本不用改。

### 复用内核产物

把完整的 `build/kernel/artifacts/` 复制到另一份仓库的相同位置，无需复制内核源码和编译目录。运行 `./build.sh verify-kernel`（或 `python3 scripts/kernel_artifacts.py verify /path/to/artifacts`）。`SHA256SUMS` 使用相对路径，在产物目录中也能运行 `sha256sum -c SHA256SUMS`。校验工具还会拒绝额外文件、符号链接及版本不符的模块目录。校验和用于检查意外变化，不是签名。UFS 打包时会比对清单摘要与安装模块时写入的 `/etc/gs865-kernel.sha256`。

## 重新构建

干净构建每次都会重新导出提交、打补丁、合并配置，所以是一次完整编译。如果只是改
`build/kernel/linux` 里已有的文件：

```sh
./scripts/build-kernel.sh --incremental
```

这种模式直接复用现有源码、`.config` 和目标文件，只跑 `make`。补丁与 `kernel/config/`
下的改动**不会**重新应用——那些要干净构建。构建被打断后也可以这样继续。

改过 `kernel/patches/` 或 `kernel/config/` 之后需要干净构建。下面的选项分别使用，执行前保存改动和产物。清理会拒绝符号链接和非工具管理的目录。`--clean-all` 只移除内核构建目录和受管的 Linux Git 缓存，不清理 BusyBox、Debian 软件包或根镜像。

```sh
./scripts/build-kernel.sh --rebuild   # 删掉构建目录，然后重新完整构建
./scripts/build-kernel.sh --clean     # 只删构建目录，不构建(手动操作)
./scripts/build-kernel.sh --clean-all # 同时清理受管的 Linux Git 缓存
```

`Image` 和模块必须出自同一次构建。更新内核时保留原启动文件和旧模块目录，同步新模块并运行 `depmod`。只更新内核时保留原根文件系统和 UUID。
