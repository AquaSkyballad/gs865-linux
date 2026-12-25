# SoC 与内存

[English](../../../en/reference/hardware/soc.md)

## SoC

| 项目 | 内容 |
| --- | --- |
| 型号 | Qualcomm **QCS8250**(与 SM8250 / kona 同源，物联网型号) |
| 内部代号 | kona-iot，Chip Ver 2.1，`Platform=HDK` |
| 板标识 | `qcom,msm-id = <481 0x20001>`，`qcom,board-id = <0x1001f 1>` |
| 制程与核心 | 1× Cortex-A77 @2.84 GHz、3× A77 @2.42 GHz、4× Cortex-A55 @1.8 GHz |

SoC 上的主要计算单元：

| 单元 | 说明 |
| --- | --- |
| GPU | Adreno 650(GMU/微码固件 `a650_gmu.bin`、`a650_sqe.fw`、`a650_zap.mbn`) |
| Hexagon DSP | 698，含 LPASS 音频、ADSP 计算、CDSP |
| NPU | 230，厂商标称整机约 15 TOPS |
| ISP | Spectra 480 |
| 视频 | 编码 4K@120 / 8K@30，解码 4K@240 / 8K@60，支持 H.264 HP、H.265 Main10、VP8、HDR10/HLG 10bit(厂商手册) |
| 显示 | 两路 MIPI DSI(DSI0 / DSI1)+ 一路 DisplayPort，见[显示与 HDMI](display.md) |

## 内存

8 GB LPDDR5。固件给出的物理内存映射为两段(板级 DTS)：

| 起始 | 长度 |
| --- | --- |
| `0x8000_0000` | `0x3B80_0000` |
| `0xC000_0000` | `0x1_C000_0000` |


## 备注

- NPU、SPU、摄像头链路在 Qualcomm 侧属于厂商私有实现，暂无可用接口。
- 厂商标称的编解码规格是 SoC 能力上限，实际可用的格式与时序取决于固件与板级配置。
