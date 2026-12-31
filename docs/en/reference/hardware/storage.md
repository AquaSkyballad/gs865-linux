# Storage

[中文](../../../zh/reference/hardware/storage.md)

## UFS

| Item | Value |
| --- | --- |
| Standard | UFS 3.1 (vendor manual) |
| Capacity | 128 GB or 256 GB; 128 GB parts include Samsung KLUDG4UHDC-B0E1 |
| Controller | `0x1d84000`, UFS HC (this is the 128 GB unit's configuration) |
| Inline encryption | Supported (Qualcomm ICE) |
| Partitions | GPT with A/B slots (`slot-count = 2`, factory-active slot `a`) |

## Micro SD

| Item | Value |
| --- | --- |
| Controller | `0x8804000` (SDHC) |
| Slot | Micro SD (TF) connector on the rear side |
| Use | Ordinary storage expansion; it is also the boot medium for this project's SD-card boot path |

## About the partition table

The full 97-partition layout, type GUIDs and the rebuild tool are on the
[partition table](../boot/partitions.md) page.

The partition layout is part of the device firmware (bootloader, A/B slots, `misc`, `persist`, `modem`, `bluetooth`, and so on). [Back up the affected partitions](../../getting-started.md) before flashing.

The `persist` partition holds wireless calibration data and MAC-related originals that cannot be regenerated once lost.
