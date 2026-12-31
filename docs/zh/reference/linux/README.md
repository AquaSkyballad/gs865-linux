# Linux 适配

[English](../../../en/reference/linux/README.md)

## 板级服务

[板级文件](../../../../rootfs/payload/)随 UFS 根系统安装。精简 SD 镜像只启用表中的 USB 串口服务。

| systemd 服务 | 作用 |
| --- | --- |
| `gs865-usb-gadget` | Type-C 口作为设备接入主机，导出 USB 串口 `ttyGS0`，由 `serial-getty` 自动登录 `root`。与 [1.8 V 调试串口](../hardware/serial.md)相互独立。 |
| `gs865-wifi-rebind` | 挂载真实根后，若无线设备仍未绑定，尝试交给 `ath11k_pci`。 |
| `gs865-bt-address` | 在 BlueZ 启动前从 UFS `persist` 读取 `quec_bt_mac` 设置蓝牙地址。 |
| `gs865-bt-bondable` | 通过 `bluetoothctl pairable on` 允许配对。经典蓝牙跨重启重连还需要 BlueZ 持久保存 LinkKey。 |
| `gs865-audio` | 初始化 WCD9385 音频路由。HDMI 需要[手动打开输出](../../usage/README.md#hdmi)。 |

GS865 通过主 I²S 向 HDMI 输出音频，48 kHz、16 位、双声道 PCM，不经 DisplayPort 混音器。HDMI 使用 MultiMedia2，3.5 mm 耳机使用 MultiMedia1。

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

## 重新构建

干净构建每次都会重新导出提交、打补丁、合并配置，所以是一次完整编译。如果只是改
`build/kernel/linux` 里已有的文件：

```sh
./scripts/build-kernel.sh --incremental
```

这种模式直接复用现有源码、`.config` 和目标文件，只跑 `make`。补丁与 `kernel/config/`
下的改动**不会**重新应用——那些要干净构建。构建被打断后也可以这样继续。

改过 `kernel/patches/` 或 `kernel/config/` 之后需要干净构建。下面的选项分别使用，执行前保存改动和产物。若目录是符号链接，清理也会删除链接指向的目录。

```sh
./scripts/build-kernel.sh --rebuild   # 删掉构建目录，然后重新完整构建
./scripts/build-kernel.sh --clean     # 只删构建目录，不构建(手动操作)
./scripts/build-kernel.sh --clean-all # 连上游克隆一起删，下次会重新下载
```

`Image` 和模块必须出自同一次构建。更新内核时保留原启动文件和旧模块目录，同步新模块并运行 `depmod`。只更新内核时保留原根文件系统和 UUID。
