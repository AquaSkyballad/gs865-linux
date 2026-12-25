# AidBox GS865 Linux 适配

[English](README.md)

为 AidBox GS865 提供运行 Linux 所需的板级配置、内核补丁和构建工具。GS865 基于 Qualcomm QCS8250，配备 8 GB 内存和 128/256 GB UFS 存储。

# ***在开始之前，你需要确保你的设备没有锁，因为本仓库的方案需要修改ABL/XBL，不仅仅要解 bootloader 锁。另外，Fanconn 的一些固件会启用熔断机制，这意味着你将无法修改设备！！！***

## 其实也不一定叫 GS865

这个设备又名 GT865L (Fanconn)、CTF865 (机器上面的贴纸)

阿加犀官网文档见[此处](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual)。官网配图对不上，这是因为阿加犀的这个型号对应两个机型，本仓库面向的是所谓“阉割版”。
Fanconn官网文档见[此处](https://wiki.fanconn.com/docs/Industry-Solution-Boards/GT865-RB5/preface)。当然，这份文档对应的是“完整版”，本仓库面向的是 Fanconn 的 GT865L 。

唯一准确的辨识方法是看主板上面的编号，应为`AJX_V1.2_20220312`

*其实你也可以对照图片，但是这要等我写完这部分文档才会有图片*


> *你可以在一些电子广告牌里面找到它们*



## 快速开始

见[上手步骤](docs/zh/getting-started.md)。

## 项目状态

### 支持的系统

| Linux内核 | 状态 |
| --- | --- |
| 6.12 | 无支持计划 |
| 7.2 | 目前最后验证过的版本，上游已 EOL；留作救援/研究镜像，不再加新功能 |
| 7.3 | 当前上游 stable，下一步迁移目标 |

> 根文件系统已是 Debian 13，运行在内部 UFS 上；内核与 initramfs 从同一块 UFS 的 FAT 分区加载。

### 启动方式

| Linux启动方式 | 状态 |
| --- | --- |
| 从 SD 卡启动(OpenABL) | Linux 7.2，可用 |
| 原生 UFS 启动(OpenABL) | Linux 7.2，可用 |
| 原生 UFS 启动(厂商 ABL) | 暂无计划 |

> 两条路线都在 ABL 里选择；如果你只选择SD启动即可保留原厂安卓。

### 功能支持

详细状态、验证等级与已知限制见 [docs/zh/features.md](docs/zh/features.md)。

| 功能 | 状态 |
| --- | --- |
| SoC 热管理 | 部分可用[^soc-them] |
| HDMI 显示 | 只在 1080p60 下验证过，其他预设未测 |
| USB-A 主机接口[^hw-usb] | 可用 |
| Adreno 650 GPU 加速 | 可用 |
| Iris H.264/HEVC 硬解 | 可用，IRIS |
| Wi-Fi | 可用 |
| BT | 可用 |
| 有线网络[^hw-eth] | 可用 |
| 3.5 mm 耳机播放 | 暂不可用，搁置[^audio] |
| 3.5 mm 麦克风收音| 不可用，搁置[^audio] |
| HDMI 立体声播放 | 可用 |
| RS232 串口 | 可用，需补元件 |
| RS485 串口 | 计划中，需补元件 |
| I2C / GPIO / PWM 扩展[^hw-gpio] | 计划中 |
| NPU | 未计划 |

[^hw-usb]: USB-A 接口通过 GL3523 USB Hub 连接。
[^hw-eth]: GS865 设计有两个千兆 RJ45 网口；常见型号只配备其中一路，另一路缺少相关元件。
[^hw-gpio]: GS865 设计有一路 I2C、4 个 GPIO 和一路 PWM；常见型号的相关扩展电路缺少元件，使用前需要补齐。
[^soc-them]: 目前可读取温度，但是还没有完成频率联动功能
[^audio]: 音频播放存在pop音和底噪问题；麦克风收音链路存在问题，无法工作

## 文档目录

- [硬件概览：整机参数、对外接口与各模块文档](docs/zh/reference/hardware/README.md)
- [构建内核、模块、设备树和 initramfs](docs/zh/installation/build.md)
- [刷入OpenABL](docs/zh/installation/openabl.md)
- [准备启动 SD 卡与外设固件](docs/zh/installation/sd.md)
- [从内部 UFS 启动](docs/zh/installation/ufs.md)
- [制作根文件系统镜像](docs/zh/installation/rootfs.md)
- [分区表与重建工具](docs/zh/reference/boot/partitions.md)（实验性）
- 硬件概况与补元件指南: *待补充*


## 许可证

- 本项目原创代码采用 [MIT 许可证](LICENSES/MIT.txt)，文件另有说明的除外。
- 本项目原创文档，包括本 README，采用 [CC BY-SA 4.0 许可证](LICENSES/CC-BY-SA-4.0.txt)，文件另有说明的除外。
- 引用或修改的上游及第三方材料保留其原有许可证和版权声明，具体以相关文件及其来源说明为准。
