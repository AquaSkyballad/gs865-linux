# Flashing OpenABL

[简体中文](../../zh/installation/openabl.md)

OpenABL is a drop-in replacement for the ABL (Android bootloader) with a graphical boot menu, flashed to the `abl` partition. It only boots and draws: the display is initialised by XBL, and OpenABL renders its menu through the GOP that XBL provides. It carries no display driver of its own.

***Back up before any flashing operation.***

## Prerequisites

| Item | Requirement |
| --- | --- |
| Bootloader | Unlocked, with `abl` flashing allowed |
| EDL tool | For recovering from a bad flash |
| Your own computer | Something that can run `fastboot` (Linux, WSL or Windows) |
| Image | An OpenABL build for the SoC (GS865 is `sm8250`) |
| Backup | The current `abl_a`/`abl_b` images, or `abl.elf` from the vendor firmware package |

About EDL: the Firehose files are in the ZIP available from the [mirror downloads](https://file.aidlux.com/files?folder_id=70a0ea9e) linked by the [vendor documentation](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual). The ZIP contains `prog_firehose_ddr.elf` (the programmer), `rawprogram*.xml`, `patch*.xml`, `gpt_main*.bin`/`gpt_backup*.bin` and the partition images; the host side still needs a Firehose loader (`fh_loader.exe`, `QSaharaServer.exe`, from Qualcomm QFIL/QPST). On the unit, a small hole sits at the lower left of the rear power connector and holds a BOOT switch: hold it with a toothpick or paper clip while powering on to enter EDL mode.

## Building the image

The build needs Git, Docker and network access (the first run pulls `ghcr.io/tianocore/containers/fedora-40-dev`). From the root of this repository:

```sh
./build.sh sm8250
```

The image lands in `build/out/abl_signed-SM8250.elf`, with a matching `.sha256` file.

| Artifact | Size (reference) |
| --- | --- |
| `abl_signed-SM8250.elf` | about 520 KiB |
| `abl` partition | 1 MiB |

The image is smaller than the partition, and the rest of the partition is zeroed by the write. If a tool insists on a partition-sized file, pad the image to 1 MiB first.

## Flashing with fastboot

On A/B devices, flash both slots if you ever expect the active slot to change; otherwise switching slots brings back the old ABL. If the slot will not change, flashing the slot you boot from is enough. Check the current slot first:

```sh
fastboot getvar current-slot
```

Then flash both slots (optional):

```sh
fastboot flash abl_a abl_signed-SM8250.elf
fastboot flash abl_b abl_signed-SM8250.elf
```

Two `OKAY` lines (`Sending` and `Writing`) plus `Finished` mean success.

## Flashing from the device

When the device already boots Linux from an SD card, the partition can be written directly, with no fastboot. Find `abl_a` by its GPT partition name first (the device node differs between firmware builds):

```sh
lsblk -o NAME,SIZE,PARTLABEL | grep -w abl_a
```

Record the read-back hash before writing, and compare afterwards:

```sh
dd if=/dev/<abl_a> of=/tmp/abl-backup.img bs=1M
sha256sum /tmp/abl-backup.img
dd if=abl_signed-SM8250.elf of=/dev/<abl_a> bs=4096 conv=fsync
dd if=/dev/<abl_a> bs=4096 count=<image size/4096> | sha256sum
sync
```

The last hash must match `build/out/abl_signed-SM8250.elf.sha256`. Trailing zeros in the partition do not affect loading.

## Verifying

- Under fastboot, `getvar current-slot` returning a slot means ABL is running.

## The menu does not open by itself

The menu program runs on every boot but **boots straight through** by default without drawing anything. The menu appears only when:

| Trigger | Notes |
| --- | --- |
| Holding Delete or Volume Down | Needs a USB keyboard |
| `fastboot reboot bootloader` | Restarts into fastboot and shows the menu |
| A boot fails | The menu opens and shows why |
| Boot entry picker | Configured entries with a wait time |

Note that the vendor XBL initialises HDMI at 4K, and OpenABL follows that resolution, so a display that does not accept 4K may show nothing.
*The vendor XBL can be modified to output 1080p instead; the procedure is still to be written.*

## Rolling back

Flash the vendor ABL (`abl.elf` from the firmware package) or the previously backed-up `abl` image:

```sh
fastboot flash abl_a abl.elf
fastboot flash abl_b abl.elf
```

The same applies from inside the device. After the rollback the menu is gone and the vendor's fastboot behaviour is back.

## Caveats

- Write only `abl_a`/`abl_b` (1 MiB). `xbl`/`xbl_config` are earlier in the chain; a bad write there leaves no fastboot at all.
- Do not cut power while flashing. A broken ABL shows up as no USB response at power-on, and recovery then needs EDL (9008).
