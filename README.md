# Linux on AidBox GS865

[简体中文](README.zh-CN.md)

Board configuration, kernel patches, and build tools for running Linux on the AidBox GS865. The GS865 is based on the Qualcomm QCS8250 and comes with 8 GB of RAM and 128 GB or 256 GB of UFS storage.

See the [official AidBox GS865 documentation](https://docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual).

## Project status

### Supported systems

| Linux kernel | Status |
| --- | --- |
| 6.12 | No support planned |
| 7.2 | Currently tested version, EOL. May be kept later as a rescue boot image on a TF card, with no new feature work |
| Next LTS | Planned migration to the next LTS kernel, which will become the main maintained target |

> Debian 12 is used as the root filesystem for now, with a planned move to Debian 13 for newer GPU/VPU driver support.

### Boot options

| Linux boot option | Status |
| --- | --- |
| SD card boot (OpenABL) | Boots Linux 7.2; installation instructions in progress |
| Native UFS boot (OpenABL) | Planned for the next Linux LTS kernel; not yet supported |
| Native UFS boot (vendor ABL) | Not planned |

> Debian arm64 already boots from an SD card through OpenABL, and booting from the TF card keeps the original Android system intact.

### Feature support

| Feature | Status |
| --- | --- |
| SoC thermal management | Partly working[^soc-them] |
| HDMI 1080p display | Working |
| USB-A host ports[^hw-usb] | Working |
| Adreno 650 GPU acceleration | Working |
| Iris H.264/HEVC hardware decoding | Working, via Iris |
| Wi-Fi | Working |
| BT | Working |
| Ethernet[^hw-eth] | Working |
| 3.5 mm headphone playback | Not working for now; on hold[^audio] |
| 3.5 mm microphone input | Not working; on hold[^audio] |
| HDMI stereo playback | Working |
| Microphone capture | In development |
| RS232 serial | Working, missing parts must be added |
| RS485 serial | Planned, missing parts must be added |
| I2C / GPIO / PWM expansion[^hw-gpio] | Planned |
| NPU | Not planned |

[^hw-usb]: The USB-A ports are connected through a GL3523 USB hub.
[^hw-eth]: The GS865 design includes two Gigabit Ethernet ports; common models populate one port, with components missing for the other.
[^hw-gpio]: The GS865 design includes one I2C interface, four GPIOs, and one PWM interface; common models lack components for the expansion circuitry.
[^soc-them]: Temperatures are readable, but the frequency-scaling linkage is not implemented yet.
[^audio]: Playback has pop and background-noise issues; the microphone capture path is faulty and does not work.

## Usage and development

- [Hardware overview: chassis, external ports, and per-module documents](docs/en/hardware/README.md)
- [Build the kernel, modules, device tree, and initramfs](docs/en/build.md)
- [Flash OpenABL](docs/en/flash-openABL.md)
- [Prepare the SD card and install peripheral firmware](docs/en/boot-from-sd.md)
- [Build the root filesystem image](docs/en/rootfs.md)
- Hardware overview and missing-parts guide: *to be added*

## Licensing

- Original project code is licensed under the [MIT License](LICENSES/MIT.txt), unless a file specifies otherwise.
- Original documentation, including this README, is licensed under [CC BY-SA 4.0](LICENSES/CC-BY-SA-4.0.txt), unless a file specifies otherwise.
- Upstream-derived and third-party material retains its applicable license and copyright notices. See the relevant files and their attribution.
