# System recovery

[简体中文](../../zh/installation/recovery.md)

For the initial backup, [start with section 1 of the installation guide](../getting-started.md). The steps below cover an interrupted installation or rollback.

## Fastboot still connects

- **Interrupted Android erase or Debian image write:** Save the error output and stay in fastboot. Check the cable, power and images. Once `verify` and `check` pass again, [flash the complete pair](ufs.md#45-check-the-device-without-writing). To recover files first, use a rescue card to access your backup before writing again.

> Restoring `abl_a` alone cannot restore Android after boot or recovery images have been cleared. Export Debian data first. Check the original backup for `boot_a`, `boot_b`, `recovery_a` and `recovery_b` as well as `vm-system_a`. Prepare the matching factory system and Android data partition. Do not restore Android boot paths while you still need the Debian root filesystem.

## Restore the factory bootloader

Open the backup directory on the host and run `sha256sum -c SHA256SUMS`. Connect only the target GS865. Run `fastboot devices`, check the single listed device, then run `read -r serial` and enter the serial from the first column. Confirm slot `a` with `fastboot -s "$serial" getvar current-slot`.

> [!CAUTION]
> Write back only if `abl_a` was the only partition changed during installation and `abl_a.img` is this device’s original 1 MiB image saved before installing OpenABL.

```sh
fastboot -s "$serial" flash abl_a abl_a.img
```

Reboot only after `OKAY` for both sending and writing. Restoring factory ABL removes the OpenABL menu on that slot. It restores only the bootloader. After a UFS installation, the original system partitions and user data also need restoring.

## Rescue card and 9008

OpenABL in `Auto` mode prefers internal volumes. Inserting a [bootable SD card](sd.md) does not guarantee an SD boot, and a USB keyboard cannot force one. After login, run `findmnt -no SOURCE /`. Do not proceed with SD recovery unless the root device is `/dev/loopN`. Inspect UFS read-only first and identify partitions by name.

If there is no menu and fastboot is missing, check power and try another data cable. For Qualcomm EDL (9008), [follow sections 1.3–1.4](../getting-started.md#13-get-the-factory-rom-and-firehose-programmer) to prepare Firehose and connect. Inspect the partitions read-only first and use the [backup verified in section 1.6](../getting-started.md#16-check-and-store-the-backup) for this device. The GPT in a factory ROM may not match the device. Flashing it can leave the board unbootable and destroy user data.
