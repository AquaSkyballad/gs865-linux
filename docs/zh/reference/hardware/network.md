# 网络

[English](../../../en/reference/hardware/network.md)

## 无线：Wi-Fi 与蓝牙共用一颗组合芯片

| 项目 | 值 |
| --- | --- |
| 芯片 | QCA6391(PCI ID `17cb:1101`，厂商固件目录名 `qca6390`，与 QCA6390 同族) |
| 射频前端 | QM42391 |
| Wi-Fi 规格 | Wi-Fi 6，2×2 MIMO，2.4 GHz + 5 GHz，802.11a/b/g/n/ac/ax |
| 蓝牙规格 | BT 5.1，与 Wi-Fi 共用同一颗组合芯片 |
| Wi-Fi 总线 | PCIe(RC0，基址 `0x1c00000`) |
| 蓝牙总线 | UART(SE，基址 `0x998000`，`bluetooth` 子节点 compatible `qcom,qca6390-bt`)，另有 BT 使能/唤醒 GPIO(厂商设备树) |
| 固件 | Wi-Fi：`amss.bin`/`m3.bin`/`board-2.bin`(BDF 来自机器UFS中 `persist`)；蓝牙：`htbtfw20.tlv` + `htnv20.bin`(来自机器UFS中 `bluetooth_a`) |

## 有线：RTL8111H

| 项目 | 值 |
| --- | --- |
| 芯片 | **Realtek RTL8111H**(PCI ID `10ec:8168`，8111/8168 同族) |
| 总线 | PCIe RC2(基址 `0x1c10000`)，单 lane |
| 速率 | 10/100/1000 Mbit/s 自适应 |
| 接口数 | 设计 **2 个 RJ45**；常见型号只焊其中一路，另一路只有RC |
| MAC 地址 | 板上没有 EEPROM 存 MAC，默认地址由驱动随机生成 |

## PCIe 拓扑

| 控制器 | 基址 | 用途 |
| --- | --- | --- |
| RC0 | `0x1c00000` | QCA6391(Wi-Fi) |
| RC1 | `0x1c08000` | 空槽(疑似另一路空焊的有线网口) |
| RC2 | `0x1c10000` | RTL8111H(有线网口) |

厂商 HDK 设备树里还带有 `wil6210`(60 GHz)等节点，应该是开发板遗留。

## 蜂窝与天线

| 项目 | 值 |
| --- | --- |
| 蜂窝 | 5G M.2 B-key 模组可选配(常见型号没装) |
| SIM | 1 × Nano SIM 卡槽 |
| 天线口 | 面板 3 个：2 × Wi-Fi + 1 x BT (如果加装蜂窝模块要自己想办法把天线引出来)|
| GNSS | 由蜂窝模组提供 |

蜂窝模块安装在主板的M.2 B-key座子上，为USB3.0协议，通往GL3523

## 待确认

- 只焊一路 RJ45 的型号具体是哪几路(左/右口)，以及缺件清单。
