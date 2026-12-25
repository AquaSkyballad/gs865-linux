# SoC and memory

[中文](../../../zh/reference/hardware/soc.md)

## SoC

| Item | Value |
| --- | --- |
| Part | Qualcomm **QCS8250** (same silicon family as SM8250 / kona, IoT SKU) |
| Internal name | kona-iot, chip ver 2.1, `Platform=HDK` |
| Board IDs | `qcom,msm-id = <481 0x20001>`, `qcom,board-id = <0x1001f 1>` |
| Cores | 1× Cortex-A77 @2.84 GHz, 3× A77 @2.42 GHz, 4× Cortex-A55 @1.8 GHz |

Main compute blocks on the SoC:

| Block | Notes |
| --- | --- |
| GPU | Adreno 650 (GMU/microcode firmware `a650_gmu.bin`, `a650_sqe.fw`, `a650_zap.mbn`) |
| Hexagon DSP | 698, hosts LPASS audio, ADSP compute and CDSP |
| NPU | 230, vendor rates the whole box at roughly 15 TOPS |
| ISP | Spectra 480 |
| Video | encode 4K@120 / 8K@30, decode 4K@240 / 8K@60; H.264 HP, H.265 Main10, VP8, HDR10/HLG 10-bit (vendor manual) |
| Display | Two MIPI DSI links (DSI0 / DSI1) plus one DisplayPort, see [display](display.md) |

## Memory

8 GB LPDDR5. The firmware describes the physical map as two ranges (board DTS):

| Start | Size |
| --- | --- |
| `0x8000_0000` | `0x3B80_0000` |
| `0xC000_0000` | `0x1_C000_0000` |


## Notes

- NPU, SPU and the camera pipeline are vendor-private on the Qualcomm side; no usable interface is available.
- The codec figures in the vendor manual are SoC capabilities. What a given board actually exposes depends on firmware and board configuration.
