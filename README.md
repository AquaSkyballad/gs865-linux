# AidBox GS865 Linux port

[简体中文](README.zh-CN.md)

Board configuration, kernel patches and build tooling needed to run Linux on the AidBox GS865. The GS865 is based on the Qualcomm QCS8250, with 8 GB of RAM and 128/256 GB of UFS storage.

# ***Before you start, make sure your device is not locked: this project changes ABL/XBL, which takes more than an unlocked bootloader. Some Fanconn firmware enables fuses, and then you will not be able to modify the device at all!!!***

## It is not always called GS865

The device is also known as GT865L (Fanconn) and CTF865 (the sticker on the unit).

Aidlux documentation is [here](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual). The pictures there do not match: Aidlux sells two models under this name, and this repository targets the cut-down one.
Fanconn documentation is [here](https://wiki.fanconn.com/docs/Industry-Solution-Boards/GT865-RB5/preface). That one describes the full version; this repository targets Fanconn's GT865L.

The only reliable way to tell them apart is the number printed on the main board, which should be `AJX_V1.2_20220312`.

*You can also compare the pictures, but that has to wait until this part of the documentation has images*

> *You can find them in electronic advertising boards*

## Quick start

See [Getting started](docs/en/getting-started.md).

## Project status

### Supported systems

| Linux kernel | Status |
| --- | --- |
| 6.12 | No support planned |
| 7.2 | Last version tested on this board; upstream EOL. Kept as a rescue/research image, no new feature work |
| 7.3 | Current upstream stable, the next migration target |

> The root filesystem is Debian 13 running on the internal UFS; kernel and initramfs are loaded from a FAT partition on the same UFS.

### Boot options

| Linux boot option | Status |
| --- | --- |
| SD card boot (OpenABL) | Linux 7.2, working |
| Native UFS boot (OpenABL) | Linux 7.2, working |
| Native UFS boot (vendor ABL) | Not planned |

> Both routes are selected in ABL; choosing SD boot alone keeps the vendor Android in place.

### Feature support

Detailed status, verification levels and known limits: [docs/en/features.md](docs/en/features.md).

| Feature | Status |
| --- | --- |
| SoC thermal management | Partly working[^soc-them] |
| HDMI display | Working at 1080p60 only; other presets untested |
| USB-A host ports[^hw-usb] | Working |
| Adreno 650 GPU acceleration | Working |
| Iris H.264/HEVC hardware decoding | Working, via Iris |
| Wi-Fi | Working |
| BT | Working |
| Ethernet[^hw-eth] | Working |
| 3.5 mm headphone playback | Not working for now; on hold[^audio] |
| 3.5 mm microphone input | Not working; on hold[^audio] |
| HDMI stereo playback | Working |
| RS232 serial | Working, missing parts must be added |
| RS485 serial | Planned, missing parts must be added |
| I2C / GPIO / PWM expansion[^hw-gpio] | Planned |
| NPU | Not planned |

[^hw-usb]: The USB-A ports are connected through a GL3523 USB hub.
[^hw-eth]: The GS865 design includes two Gigabit Ethernet ports; common models populate one port, with components missing for the other.
[^hw-gpio]: The GS865 design includes one I2C interface, four GPIOs, and one PWM interface; common models lack components for the expansion circuitry.
[^soc-them]: Temperatures are readable, but the frequency-scaling linkage is not implemented yet.
[^audio]: Playback has pop and background-noise issues; the microphone capture path is faulty and does not work.

## Documentation

- [Hardware overview: chassis, external ports, and per-module documents](docs/en/reference/hardware/README.md)
- [Build the kernel, modules, device tree, and initramfs](docs/en/installation/build.md)
- [Flash OpenABL](docs/en/installation/openabl.md)
- [Prepare the SD card and install peripheral firmware](docs/en/installation/sd.md)
- [Boot from the internal UFS](docs/en/installation/ufs.md)
- [Build the root filesystem image](docs/en/installation/rootfs.md)
- [Partition table and rebuild tool](docs/en/reference/boot/partitions.md) (experimental)
- Hardware overview and missing-parts guide: *to be added*

## Licensing

- Original project code is licensed under the [MIT License](LICENSES/MIT.txt), unless a file specifies otherwise.
- Original documentation, including this README, is licensed under [CC BY-SA 4.0](LICENSES/CC-BY-SA-4.0.txt), unless a file specifies otherwise.
- Upstream-derived and third-party material retains its applicable license and copyright notices. See the relevant files and their attribution.
