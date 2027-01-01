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

SPMI 总线上枚举到的 PMIC：

| PMIC | SPMI 地址 | 主要职责 |
| --- | --- | --- |
| PM8150 | `0`、`1` | 主 PMIC：CPU/GPU 供电、RTC(`pmic@0` 下的 `rtc@6000`)、ADC、GPIO |
| PM8150B | `2`、`3` | 充电与 Type-C/PD(`typec@1500`)、VBUS(`usb-vbus-regulator@1100`)、电量计 |
| PM8150L | `4`、`5` | 摄像头/显示等模拟与 LDO |

只在厂商设备树里出现、板上未枚举到的：

| PMIC | SPMI 地址 | 说明 |
| --- | --- | --- |
| PM8009 | `a`、`b` | 辅助 LDO/SMPS，厂商 DT 声明两颗，SPMI 总线上未应答 |
| pmxprairie | `8`、`9` | 厂商 DT 里另有这两颗，职责未知 |


## 与板级功能相关的电源控制

| 功能 | 控制方式 |
| --- | --- |
| HDMI 桥片供电 | GPIO 61 使能 3.3 V、GPIO 11 使能 1.2 V(板级 DTS `gpio-hog`) |
| PCIe RC2(RTL8111H 网口) | GPIO 7、89、111 拉高供电；CLKREQ# 使用 GPIO 86(`pci_e2` 功能) |
| PCIe RC1 | GPIO 48 拉高供电 |
| USB-A 口 5 V | GPIO 117 使能 boost(厂商设备树里的 `usb2_ext_5v_boost` 节点) |
| 扬声器功放 | 板上未装配；GPIO 26 / GPIO 127 是设备树从开发板沿用的功放掉电脚，实际无对应器件 |
| 音频编解码器复位 | GPIO 32(低有效) |
| 主 MI2S MCLK | GPIO 136 |

## RTC

PM8150 的 RTC（`rtc0`）需要有效的RTC电池才能在主电源断开后继续计数。SPMI 限制 RTC 设时，系统只使用计数差，不把原始读数当作 UTC。

本次启动经 `systemd-timesyncd` 校时后，`gs865-rtc-save.timer` 定期保存 UTC 和可用的计数。开机时 `gs865-rtc-restore.service` 按计数差推算系统时间。若计数不可读、回退或跳变超过 366 天，只用保存的 UTC 作为时间下限。没有记录时直接继续启动。计数复位后需要联网校准才能获得准确时间。
