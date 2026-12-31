# AidBox GS865 Linux port

[简体中文](README.zh-CN.md)

Board configuration, kernel patches and build tooling needed to run Linux on the AidBox GS865. The GS865 is based on the Qualcomm QCS8250, with 8 GB of RAM and 128/256 GB of UFS storage.

# **Before you start: check bootloader write access**

Unlocking the Android bootloader alone is not enough. Check that the device allows writes to the bootloader partitions you intend to change (ABL or XBL). Some Fanconn firmware versions set hardware fuses that prevent replacement. If you cannot confirm write access, do not flash the device.

**[Start here for your first installation](docs/en/getting-started.md)** · [Feature support](docs/en/features.md)

## Identifying the board

Fanconn calls this device the GT865L. The sticker on the enclosure may say CTF865.

AidLux uses the GS865 name for two variants. The photo in the [AidLux manual](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual) shows a different configuration. The [Fanconn guide](https://wiki.fanconn.com/docs/Industry-Solution-Boards/GT865-RB5/preface) covers the fully populated model. This project targets the GT865L, which has fewer components fitted.

Check the number printed on the PCB rather than relying on the enclosure or product name. It must read **`AJX_V1.2_20220312`**.

> *You can also find these boards in some digital signage displays.*

## Documentation

| I want to… | Start here |
| --- | --- |
| Install for the first time | [Back up, prepare OpenABL and build Linux](docs/en/getting-started.md) |
| Choose a target after building | [Install to UFS (replaces the system and user data)](docs/en/installation/ufs.md) or [prepare an SD card (keep Android)](docs/en/installation/sd.md) |
| Log in and check the boot device | [First boot](docs/en/installation/first-boot.md) |
| Connect to a network, use Bluetooth or play HDMI audio | [Using and maintaining Debian](docs/en/usage/README.md) |
| Fix a build, flashing or boot problem | [Troubleshooting by symptom](docs/en/troubleshooting/README.md) · [Recovery](docs/en/installation/recovery.md) |
| Identify ports and populated components | [Hardware overview](docs/en/reference/hardware/README.md) · [Before modifying the board](docs/en/hardware-mods/README.md) |
| Learn how the system works | [Boot and partitions](docs/en/reference/boot/README.md) · [Peripheral firmware](docs/en/reference/firmware/README.md) · [Linux support](docs/en/reference/linux/README.md) |

## Linux support and boot options

### Kernel support

| Linux kernel | Root filesystem | Status |
| --- | --- | --- |
| 7.2 | Debian 13 | Last tested version. Upstream support has ended. Retained for recovery and research, with no new features planned. |
| 7.3 LTS | Debian 13 (planned) | Current upstream stable release and the next migration target. |

### Boot options

| Boot method | Status | Notes |
| --- | --- | --- |
| SD card (OpenABL) | Working with Linux 7.2 | Keeps the factory Android system on UFS. |
| Native UFS (OpenABL) | Working with Linux 7.2 | Replaces Android with Linux. |
| UFS + NVMe (OpenABL) | Not planned; feasibility unknown | Start from UFS and use an NVMe SSD in the board’s M.2 slot for the root filesystem. |
| Native UFS (factory ABL) | Not planned | — |

## Licensing

- Original project code is licensed under the [MIT License](LICENSES/MIT.txt), unless a file specifies otherwise.
- Original documentation, including this README, is licensed under [CC BY-SA 4.0](LICENSES/CC-BY-SA-4.0.txt), unless a file specifies otherwise.
- Upstream-derived and third-party material retains its applicable license and copyright notices. See the relevant files and their attribution.
