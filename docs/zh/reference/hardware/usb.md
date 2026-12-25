# USB

[English](../../../en/reference/hardware/usb.md)

## 控制器与拓扑

| 接口 | 控制器 | 说明 |
| --- | --- | --- |
| USB Type-C(调试/OTG) | dwc3 @ `0xa60000` | 默认设备模式：接主机做 ADB、刷机、串口 gadget |
| USB 3.0 Type-A × 3 | dwc3 @ `0xa80000` → **GL3523** Hub | 面板上 2 + 1 分组，5 Gbps |

| 辅助器件 | 说明 |
| --- | --- |
| GL3523 | USB 3.0 Hub 控制器，把一路主机口扩成 3 个 A 口 |
| FSA4480 | Type-C 模拟音频开关(厂商设备树里挂在 `i2c@884000`、地址 `0x43`)，用于 USB-C 耳机/模拟音频切换；**本机未确认装配**(本机 3.5 mm 是独立插座，可能用不到它) |
| PM8150B TCPM | Type-C 的 CC 检测与 PD 角色协商 |
| USB3 PHY | QMP PHY，两路分别服务两个 dwc3 控制器 |
| A 口 5 V | GPIO 117 使能 boost 供电(厂商设备树节点 `usb2_ext_5v_boost`) |

## Type-C 口

- 主要用途是**调试**：连接到 PC 后作为 USB 设备出现(ADB、刷机、USB gadget 串口 `ttyGS0`)。
- 厂商提示部分 C-to-C 线可能不被识别，建议使用 A-to-C 数据线。
- 是否支持从该口取电/供电、支持哪些 PD 档位，厂商资料未提及。

## USB-A 口

- 3 个 USB 3.0(5 Gbps)A 口，经过 GL3523 Hub，共享上游USB3带宽。
- 可用于 UVC 摄像头、USB 转串口、U 盘、键鼠等常规外设。
- A 口供电由 GPIO 117 控制的 5 V boost 提供。

## 待确认

- 每个 A 口的限流值与过流保护方式。
- Type-C 口是否支持 DisplayPort Alt Mode(手册未提及)。
