# AidBox GS865 Linux 适配

为 AidBox GS865 提供运行 Linux 所需的板级配置、内核补丁和构建工具。GS865 基于 Qualcomm QCS8250，配备 8 GB 内存和 128/256 GB UFS 存储。

阿加犀官网文档见[此处](https://docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual)

## 项目状态

### 启动方式

| Linux启动方式 | 状态 |
| --- | --- |
| 从 SD 卡启动（OpenABL） | 可启动，安装流程整理中 |
| 原生 UFS 启动（OpenABL） | 计划中 |
| 原生 UFS 启动（厂商 ABL） | 暂无计划 |

> 项目已通过 OpenABL 从 SD 卡启动 Debian arm64，使用基于 Linux 6.12 的内核。保留设备原有的 Android 系统。

### 功能支持

| 功能 | 状态 |
| --- | --- |
| HDMI 1080p 显示 | 可用 |
| USB-A 主机接口[^hw-usb] | 可用 |
| Adreno 650 GPU 加速 | 可用 |
| Wi-Fi | 可用 |
| 有线网络[^hw-eth] | 可用 |
| 3.5 mm 耳机播放 | 可用 |
| 麦克风采集 | 开发中 |
| RS232 串口 | 可用 |
| RS485 串口 | 计划中 |
| I2C / GPIO / PWM 扩展[^hw-gpio] | 计划中 |
| NPU | 未计划 |

[^hw-usb]: USB-A 接口通过 GL3523 USB Hub 连接。
[^hw-eth]: GS865 设计有两个千兆 RJ45 网口；常见型号只配备其中一路，另一路缺少相关元件。
[^hw-gpio]: GS865 设计有一路 I2C、4 个 GPIO 和一路 PWM；常见型号的相关扩展电路缺少元件，使用前需要补齐。

## 使用和开发

仓库正在整理中。板级设备树、内核配置、构建工具和使用文档将陆续加入。构建、固件安装、SD 卡启动和系统恢复步骤会随相关内容一同提供。

本项目基于 Linux 主线内核开展适配；目前使用的上游基线是 Linux v6.12。

## 许可证

- 本项目原创代码采用 [MIT 许可证](LICENSES/MIT.txt)，文件另有说明的除外。
- 本项目原创文档，包括本 README，采用 [CC BY-SA 4.0 许可证](LICENSES/CC-BY-SA-4.0.txt)，文件另有说明的除外。
- 引用或修改的上游及第三方材料保留其原有许可证和版权声明，具体以相关文件及其来源说明为准。
