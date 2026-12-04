# AidBox GS865 Linux 适配

[English](README.md)

为 AidBox GS865 提供运行 Linux 所需的板级配置、内核补丁和构建工具。GS865 基于 Qualcomm QCS8250，配备 8 GB 内存和 128/256 GB UFS 存储。

阿加犀官网文档见[此处](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual)

## 项目状态

### 支持的系统

| Linux内核 | 状态 |
| --- | --- |
| 6.12 | 无支持计划 |
| 7.2 | 目前测试的版本，EOL，未来可能留作救援启动用镜像，提供TF启动，但是不会有新功能支持 |
| 下一个LTS | 计划迁移到下一个LTS内核，并作为主力维护对象 |

> 目前使用Debian 12 作为roofs，但是计划迁移到Debian 13以获得更新的GPU/VPU驱动支持

### 启动方式

| Linux启动方式 | 状态 |
| --- | --- |
| 从 SD 卡启动（OpenABL） | 可启动 Liunx 7.2，安装流程整理中 |
| 原生 UFS 启动（OpenABL） | 计划在下一个Linux LTS内核上开展，尚不可用 |
| 原生 UFS 启动（厂商 ABL） | 暂无计划 |

> Debian arm64 已通过 OpenABL 从 SD 卡启动，从TF卡启动可保留原厂 Android。

### 功能支持

| 功能 | 状态 |
| --- | --- |
| SoC 热管理 | 部分可用[^soc-them] |
| HDMI 1080p 显示 | 可用 |
| USB-A 主机接口[^hw-usb] | 可用 |
| Adreno 650 GPU 加速 | 可用 |
| Iris H.264/HEVC 硬解 | 可用，IRIS |
| Wi-Fi | 可用 |
| BT | 可用 |
| 有线网络[^hw-eth] | 可用 |
| 3.5 mm 耳机播放 | 暂不可用，搁置[^audio] |
| 3.5 mm 麦克风收音| 不可用，搁置[^audio] |
| HDMI 立体声播放 | 可用 |
| 麦克风采集 | 开发中 |
| RS232 串口 | 可用，需补元件 |
| RS485 串口 | 计划中，需补元件 |
| I2C / GPIO / PWM 扩展[^hw-gpio] | 计划中 |
| NPU | 未计划 |

[^hw-usb]: USB-A 接口通过 GL3523 USB Hub 连接。
[^hw-eth]: GS865 设计有两个千兆 RJ45 网口；常见型号只配备其中一路，另一路缺少相关元件。
[^hw-gpio]: GS865 设计有一路 I2C、4 个 GPIO 和一路 PWM；常见型号的相关扩展电路缺少元件，使用前需要补齐。
[^soc-them]: 目前可读取温度，但是还没有完成频率联动功能
[^audio]: 音频播放存在pop音和底噪问题；麦克风收音链路存在问题，无法工作

## 使用和开发

- [硬件概览：整机参数、对外接口与各模块文档](docs/zh/hardware/README.md)
- [构建内核、模块、设备树和 initramfs](docs/zh/build.md)
- [刷入OpenABL](docs/zh/flash-openABL.md)
- [准备启动 SD 卡与外设固件](docs/zh/boot-from-sd.md)
- [制作根文件系统镜像](docs/zh/rootfs.md)
- 硬件概况与补元件指南: *待补充*


## 许可证

- 本项目原创代码采用 [MIT 许可证](LICENSES/MIT.txt)，文件另有说明的除外。
- 本项目原创文档，包括本 README，采用 [CC BY-SA 4.0 许可证](LICENSES/CC-BY-SA-4.0.txt)，文件另有说明的除外。
- 引用或修改的上游及第三方材料保留其原有许可证和版权声明，具体以相关文件及其来源说明为准。
