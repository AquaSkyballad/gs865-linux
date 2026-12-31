# GS865 硬件概览

[English](../../../en/reference/hardware/README.md)

本文按模块记录 AidBox GS865 设备的硬件情况

## 整机参数

| 项目 | 参数 |
| --- | --- |
| 型号 | AidBox GS865 |
| SoC | Qualcomm QCS8250(kona-iot，Chip Ver 2.1，`Platform=HDK`) |
| CPU | 1× Cortex-A77 @2.84 GHz、3× A77 @2.42 GHz、4× A55 @1.8 GHz |
| GPU | Adreno 650 |
| DSP / NPU | Hexagon 698、Spectra 480 ISP、NPU 230(标称约 15 TOPS) |
| 内存 | 8 GB LPDDR5 |
| 存储 | 128 GB 或 256 GB UFS 3.1 |
| 电源 | 12 V DC 输入 |
| 外形 | 185 × 102 × 35.5 mm，金属外壳 |

## 接口

| 接口 | 数量 | 形态 |
| --- | --- | --- |
| HDMI 输出 | 1 | 标准 HDMI 口，标称 HDMI 2.0 / 4K60 |
| USB 3.0 Type-A | 3 | 5 Gbps，面板上 2 + 1 分组 |
| USB 3.0 Type-C | 1 | OTG / 调试口，接主机做 ADB 与刷机 |
| 千兆 RJ45 | 2(设计) | 10/100/1000 自适应；**常见型号只装配一路** |
| RS232 | 1 | DB9 公头，标准 RS-232 电平, **常见型号不装配** |
| RS485 | 1 | 3pin端口，**常见型号不装配** |
| 3.5 mm 耳机口 | 1 | CTIA 美标四线（TRRS），立体声输出和耳麦麦克风输入 |
| 3.5mm 麦克风输入 | 1 | 外接麦克风 |
| Nano SIM | 1 | 配 M.2 蜂窝 模组使用 |
| M.2 B-key(USB3)| 1 | 位于主板上，可安装蜂窝模块 |
| Micro SD | 1 | TF 卡槽 |
| 天线口 | 3 | 见[网络](network.md) |
| 扩展 | 1×I2C、4×GPIO、1×PWM | 常见型号相关电路缺件，需补齐 |
| 电源 | 2 | 12 V DC5525 输入 + 5V DC5525 输出 + 电源开关 + 单色运行指示灯 |

## 模块索引

| 文档 | 内容 |
| --- | --- |
| [SoC 与内存](soc.md) | SoC、CPU/GPU/NPU、板标识、内存布局、存储介质 |
| [供电与 PMIC](power.md) | 12 V 输入、PM8150 系列、各电源域、RTC |
| [显示与 HDMI](display.md) | DSI0/DSI1、桥接芯片、HDMI 输出、原厂默认时序 |
| [音频](audio.md) | WCD9385、SoundWire、WSA881x 功放、3.5 mm、HDMI 音频 |
| [网络](network.md) | QCA6391(Wi-Fi 6 + BT 5.1)、RTL8111H、天线、SIM |
| [USB](usb.md) | dwc3 控制器、GL3523 Hub、Type-C OTG、5 V 供电 |
| [存储](storage.md) | UFS 3.1、microSD、槽位与分区概览 |
| [串口](serial.md) | RS232、RS485、调试 UART 与电平 |
| [扩展 IO](expansion-io.md) | I2C / GPIO / PWM |
| [温度传感](thermal.md) | SoC TSENS、PMIC ADC、外部热敏通道 |

相关资料：[硬件改装前检查](../../hardware-mods/README.md) · [分区布局](../boot/partitions.md) · [外设固件](../firmware/README.md) · [Linux 适配](../linux/README.md)。
