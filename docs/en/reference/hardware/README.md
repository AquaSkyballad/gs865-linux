# GS865 hardware overview

[中文](../../../zh/reference/hardware/README.md)

This page documents the hardware of the AidBox GS865, module by module.

## Chassis

| Item | Value |
| --- | --- |
| Model | AidBox GS865 |
| SoC | Qualcomm QCS8250 (kona-iot, chip ver 2.1, `Platform=HDK`) |
| CPU | 1× Cortex-A77 @2.84 GHz, 3× A77 @2.42 GHz, 4× A55 @1.8 GHz |
| GPU | Adreno 650 |
| DSP / NPU | Hexagon 698, Spectra 480 ISP, NPU 230 (vendor figure ~15 TOPS) |
| RAM | 8 GB LPDDR5 |
| Storage | 128 GB or 256 GB UFS 3.1 |
| Power input | 12 V DC |
| Dimensions | 185 × 102 × 35.5 mm, metal enclosure |

## Ports

| Port | Count | Form factor |
| --- | --- | --- |
| HDMI output | 1 | Standard HDMI, vendor says HDMI 2.0 / 4K60 |
| USB 3.0 Type-A | 3 | 5 Gbps, arranged as 2 + 1 on the panel |
| USB 3.0 Type-C | 1 | OTG / debug, connects to a host for ADB and flashing |
| Gigabit RJ45 | 2 (design) | 10/100/1000; **common SKUs populate only one** |
| RS232 | 1 | DB9 male, standard RS-232 levels, **not populated on common SKUs** |
| RS485 | 1 | 3-pin terminal, **not populated on common SKUs** |
| 3.5 mm headset jack | 1 | CTIA 4-pole (TRRS), stereo output and headset microphone input |
| 3.5 mm microphone input | 1 | External microphone |
| Nano SIM | 1 | Used with the M.2 cellular module |
| M.2 B-key (USB 3) | 1 | On the main board, accepts a cellular module |
| Micro SD | 1 | TF card slot |
| Antenna | 3 | See [network](network.md) |
| Expansion | 1×I2C, 4×GPIO, 1×PWM | Related circuitry is unpopulated on common SKUs and must be added |
| Power | 2 | 12 V DC 5525 input + 5 V DC 5525 output + power switch + single-colour status LED |

## Module index

| Document | Contents |
| --- | --- |
| [SoC and memory](soc.md) | SoC, CPU/GPU/NPU, board IDs, memory map, storage media |
| [Power and PMIC](power.md) | 12 V input, PM8150 family, rails, RTC |
| [Display and HDMI](display.md) | DSI0/DSI1, bridge chip, HDMI output, vendor default timing |
| [Audio](audio.md) | WCD9385, SoundWire, WSA881x amplifiers, 3.5 mm, HDMI audio |
| [Network](network.md) | QCA6391 (Wi-Fi 6 + BT 5.1), RTL8111H, antennas, SIM |
| [USB](usb.md) | dwc3 controllers, GL3523 hub, Type-C OTG, 5 V rail |
| [Storage](storage.md) | UFS 3.1, microSD, slots and partitions |
| [Serial](serial.md) | RS232, RS485, debug UART and voltage levels |
| [Expansion IO](expansion-io.md) | I2C / GPIO / PWM |
| [Thermal](thermal.md) | SoC TSENS, PMIC ADC, external thermistor channels |

Related: [Hardware modifications](../../hardware-mods/README.md) · [Partition layout](../boot/partitions.md) · [Peripheral firmware](../firmware/README.md) · [Linux support](../linux/README.md).
