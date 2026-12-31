# Feature support

[简体中文](../zh/features.md)

These entries cover Linux 7.2 and Debian 13 (arm64). Applications also need the relevant drivers, firmware and services after the kernel detects a device.

## Boot

| Route | State | Notes |
| --- | --- | --- |
| [Internal UFS](installation/ufs.md) | Working | OpenABL boots Debian. A fastboot installation needs no SD card. |
| [SD card](installation/sd.md) | Working | OpenABL loads Linux from the card, keeping the internal Android system. |

## Display and graphics

| Item | State | Notes |
| --- | --- | --- |
| HDMI output | 1080p60 | Linux outputs a fixed 1920×1080 at 60 Hz. |
| Other preset modes | Untested | 1080p90/120, 720p60, 1440p30/60/90/120 and 4K30/60 are in the mode table but have not been tested on a receiving display. |
| EDID negotiation | Unsupported | The bridge cannot read EDID. Timings are fixed in `board/gs865.dtsi` and the panel patch. |
| Adreno 650 (GPU) | Detected | A render device is present. Application acceleration needs userspace graphics drivers. |
| Iris video codec | Detected | Decoder and encoder nodes are present. H.264 and HEVC decoding still need checking on this image. |

## Connectivity

| Item | State | Notes |
| --- | --- | --- |
| Wi-Fi 6 | Working | Scans on 2.4 and 5 GHz; connects and transfers data on 5 GHz. |
| Bluetooth | Scanning | Pairing, reconnection and media controls still need checking. |
| Bluetooth LE | Unconfirmed | Individual LE profiles still need checking. |
| Ethernet | Working | Gigabit full duplex on the populated RJ45 port. |
| USB-A host ports | Working | Through an on-board hub. |
| USB-C | Serial console | Connect a data cable to the host. See [First login](installation/first-boot.md). |
| RS-232 | Requires populated circuitry | Separate from the 1.8 V debug UART. |
| RS485 | Not implemented | Parts missing on common models. |
| I²C, GPIO and PWM expansion | Disabled | Common models lack parts. See [hardware modifications](hardware-mods/README.md). |
| M.2 slot (USB and possible PCIe 2.0 x1) | Kernel support included | NVMe support is built into the kernel. The PCIe connection and operation with a card are unverified. |

## Audio

| Item | State | Notes |
| --- | --- | --- |
| HDMI stereo playback | Manual routing | [Play a 48 kHz stereo WAV](usage/README.md#hdmi). |
| 3.5 mm headphone playback | Not working | Pops and background noise. |
| 3.5 mm microphone / line-in | Not working | The capture path fails. |
| A2DP headset output | Unconfirmed | Playback requires pairing and selecting an audio output after discovery. |

## SoC

| Item | State | Notes |
| --- | --- | --- |
| Thermal sensors | Partly working | Temperatures are readable; frequency scaling is not linked to them yet. |
| CPU frequency scaling | Working | `schedutil`. |
| Suspend / resume | Untested | `mem` is advertised; power-key shutdown sometimes halts without cutting power. |
| NPU | Not planned | — |
| KVM | Not planned | — |

See [Using and maintaining Debian](usage/README.md) for instructions. If a device is missing, [look up the symptom](troubleshooting/README.md).
