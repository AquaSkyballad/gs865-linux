# 供电与 PMIC

[English](../../../en/reference/hardware/power.md)

## 输入与开关

| 项目 | 内容 |
| --- | --- |
| 输入 | 12 V DC(5525圆形电源口) |
| 额定电流 | 厂商手册参数表写 12 V / 5.5 A，快速开始页写 12 V / 3 A，两处口径不一致 |
| 整机功耗 | 厂商标称 10 W |
| 面板 | 电源开关 1 个、单色运行指示灯 1 个 |
| RTC电池 | 板上留有RTC电池座; 需要时可安装ML621或兼容型号，**严禁安装一次电池**|

主板上面还有一个RGB灯，不过暂不清楚由什么控制，上电亮蓝灯

## PMIC 组成

实机 SPMI 总线上枚举到的 PMIC：

| PMIC | SPMI 地址 | 主要职责 |
| --- | --- | --- |
| PM8150 | `0`、`1` | 主 PMIC：CPU/GPU 供电、RTC(`pmic@0` 下的 `rtc@6000`)、ADC、GPIO |
| PM8150B | `2`、`3` | 充电与 Type-C/PD(`typec@1500`)、VBUS(`usb-vbus-regulator@1100`)、电量计 |
| PM8150L | `4`、`5` | 摄像头/显示等模拟与 LDO |

只在厂商设备树里出现、本机未枚举到的：

| PMIC | SPMI 地址 | 说明 |
| --- | --- | --- |
| PM8009 | `a`、`b` | 辅助 LDO/SMPS，厂商 DT 声明两颗，本机 SPMI 上未应答 |
| pmxprairie | `8`、`9` | 厂商 DT 里另有这两颗，职责未知 |

*注意，DT里面有不代表设备真的有这个功能*

## 与板级功能相关的电源控制

| 功能 | 控制方式 |
| --- | --- |
| HDMI 桥片供电 | GPIO 61 使能 3.3 V、GPIO 11 使能 1.2 V(板级 DTS `gpio-hog`) |
| PCIe RC2(RTL8111H 网口) | GPIO 7、89、111 拉高供电；CLKREQ# 使用 GPIO 86(`pci_e2` 功能) |
| PCIe RC1 | GPIO 48 拉高供电 |
| USB-A 口 5 V | GPIO 117 使能 boost(厂商设备树里的 `usb2_ext_5v_boost` 节点) |
| 扬声器功放 | 本机未装配；GPIO 26 / GPIO 127 是设备树从开发板沿用的功放掉电脚，实际无对应器件 |
| 音频编解码器复位 | GPIO 32(低有效) |
| 主 MI2S MCLK | GPIO 136 |

## RTC

PM8150 内置 RTC(`rtc0`)。整机断电后 RTC 靠RTC电池供电继续计数，可在断电期间走时；时间基准与闹钟寄存器均可读。RTC 控制寄存器的写入权限由 SPMI 仲裁决定。
