# 存储

[English](../../../en/reference/hardware/storage.md)

## UFS

| 项目 | 值 |
| --- | --- |
| 标准 | UFS 3.1(厂商手册) |
| 容量 | 128 GB 或 256 GB；本机为 **Samsung KLUDG4UHDC-B0E1 128 GB** |
| 控制器 | `0x1d84000`，UFS HC(此为128GB设备的情况) |
| 内联加密 | 支持(Qualcomm ICE) |
| 分区 | GPT，A/B 双槽(`slot-count = 2`，出厂当前槽 `a`) |

厂商手册与部分宣传材料在容量/标准上写法不一致(128/256 GB UFS 3.1 与 64 GB UFS 2.1 两种说法)，以实物为准。

## Micro SD

| 项目 | 值 |
| --- | --- |
| 控制器 | `0x8804000`(SDHC) |
| 卡槽 | 背面上的 Micro SD(TF)口 |
| 用途 | 常规存储扩展；本项目的TF卡启动方式中作为启动介质 |

## 关于分区表

完整的 97 个分区、类型 GUID 与重建方法见[分区表](../boot/partitions.md)。

分区布局属于设备固件的一部分(bootloader、A/B 槽、`misc`、`persist`、`modem`、`bluetooth` 等)。刷写任何分区前**一定要记得备份**

`persist` 分区里保存着无线校准数据与 MAC 相关的原始文件，丢失后不可再生。
