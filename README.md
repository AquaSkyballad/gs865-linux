# Linux on AidBox GS865

Board configuration, kernel patches, and build tools for running Linux on the AidBox GS865. The GS865 is based on the Qualcomm QCS8250 and comes with 8 GB of RAM and 128 GB or 256 GB of UFS storage.

See the [official AidBox GS865 documentation](https://docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual).

## Project status

### Boot options

| Linux boot option | Status |
| --- | --- |
| SD card boot (OpenABL) | Boots; installation instructions in progress |
| Native UFS boot (OpenABL) | Planned |
| Native UFS boot (vendor ABL) | Not planned |

> The project boots Debian arm64 from an SD card using OpenABL and a Linux 6.12-based kernel. The device's original Android system is preserved.

### Hardware support

| Feature | Status |
| --- | --- |
| HDMI 1080p display | Working |
| USB-A host ports[^hw-usb] | Working |
| Adreno 650 GPU acceleration | Working |
| Wi-Fi | Working |
| Ethernet[^hw-eth] | Working |
| 3.5 mm headphone playback | Working |
| Microphone capture | In development |
| RS232 serial | Working |
| RS485 serial | Planned |
| I2C / GPIO / PWM expansion[^hw-gpio] | Planned |
| NPU | Not planned |

[^hw-usb]: The USB-A ports are connected through a GL3523 USB hub.
[^hw-eth]: The GS865 design includes two Gigabit Ethernet ports; common models populate one port, with components missing for the other.
[^hw-gpio]: The GS865 design includes one I2C interface, four GPIOs, and one PWM interface; common models lack components for the expansion circuitry.

## Usage and development

This repository is being prepared. Board device trees, kernel configuration, build tools, and documentation will be added as they are reviewed. Build, firmware installation, SD card boot, and system recovery instructions will accompany them.

The project builds on the mainline Linux kernel; the current upstream baseline is Linux v6.12.

## Licensing

- Original project code is licensed under the [MIT License](LICENSES/MIT.txt), unless a file specifies otherwise.
- Original documentation, including this README, is licensed under [CC BY-SA 4.0](LICENSES/CC-BY-SA-4.0.txt), unless a file specifies otherwise.
- Upstream-derived and third-party material retains its applicable license and copyright notices. See the relevant files and their attribution.
