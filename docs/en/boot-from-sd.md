# Boot from an SD card

[简体中文](../zh/boot-from-sd.md)

This guide lists what the GS865 needs in order to boot Linux from an SD card: the files, the
patches and the board-side services. It assumes the device already runs
[OpenABL](flash-openABL.md) and that the matching kernel and modules were built with the
[build guide](build.md).

## Files you need

| Artifact | Comes from | Goes to |
| --- | --- | --- |
| `Image` | `scripts/build-kernel.sh` | Root of the first SD card partition |
| `gs865.dtb` | same | Root of the first SD card partition |
| `initrd.gz` | `scripts/build-initramfs.sh` | Root of the first SD card partition |
| `modules/lib/modules/<kernel version>/` | same build as `Image` | `/lib/modules/` on the root filesystem |
| `root.img` | see [Root filesystem](rootfs.md) | Root of the second SD card partition |

The kernel and its modules must come from the same build; mismatched versions lose the display,
audio and network drivers after boot.

## SD card layout

Partition and format the card first, and back up anything already on it.

Use an MBR partition table with two partitions: the first is FAT32 and carries the boot files,
the second is exFAT and carries the root filesystem. Mark the FAT32 partition active. 1 GB is
enough for the first partition; give the rest to the second.

| Partition | Format | Contents |
| --- | --- | --- |
| First (boot) | FAT32, 4 KiB clusters | `Image`, `gs865.dtb`, `initrd.gz`, `extlinux/extlinux.conf` |
| Second (root filesystem) | exFAT | `root.img`: an ext4 filesystem image of Debian arm64, built as described in [Root filesystem](rootfs.md) |

The write order matters: start from an empty partition, write `Image` first, then the device
tree, the initramfs and the boot configuration. Text files on the card use LF line endings, and
the names and the case of the fields in `extlinux.conf` must match what the build produces.

## Boot sequence

1. OpenABL reads `extlinux/extlinux.conf` from the first partition and loads `Image`,
   `initrd.gz` and `gs865.dtb`, with the command line
   `console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw`;
2. `root=/dev/ram0` means the root comes from the initramfs first; `boot/init-sd` runs there;
3. `boot/init-sd` installs the BusyBox applets, mounts `proc`, `sys` and `dev`, and waits up to
   40 seconds for the SD controller to enumerate `/dev/mmcblk0p2`;
4. it tries the second partition as exFAT first, then ext4, and mounts `root.img` from it as a
   loop device on `/newroot`; the first partition, as vfat, is the fallback;
5. on success it moves `/dev`, `/proc`, `/sys` and the mount carrying `root.img` into the new
   root and runs `switch_root` to start Debian.

Any failure prints `GS865 init: ...` and drops to a shell, so the serial console can be used to
investigate.

If the board's BOOT LED blinks in a steady, heartbeat-like rhythm, the boot succeeded.

## Troubleshooting

If the device fails to boot, format the SD boot partition and write the files again: OpenABL
seems to handle fragmented files poorly, which is also why the write order above matters.

## Board-side services

The repository does not ship systemd units; the ones below live on the board's root filesystem
and are installed as needed. They are optional: the board boots without them, but the
corresponding behaviour is missing.

| Unit or path | Purpose | Required |
| --- | --- | --- |
| `gs865-rtc-restore.service` | restores the PM8150 RTC hardware counter into system time at boot, then hands over to NTP | Recommended: otherwise the clock jumps after every power cut |
| `systemd-timesyncd` | corrects the time once the network is up (shipped with Debian; must run after the RTC restore) | Recommended |

After installing the RTC service, compare
`journalctl -b -u gs865-rtc-restore.service -u systemd-timesyncd -o short-monotonic` with
`/sys/class/rtc/rtc0/since_epoch` to confirm the restore happens before NTP.

## Peripheral firmware

Firmware goes into `/lib/firmware/` on the root filesystem. Generic files come from the Debian
firmware packages, board files from the vendor software:

- Ethernet: `rtl_nic/rtl8168h-2.fw` (Debian `firmware-realtek`).
- Wi-Fi: `amss.bin`, `m3.bin` and the matching board data under `ath11k/QCA6390/hw2.0/`.
- GPU: `qcom/a650_sqe.fw`, `qcom/a650_gmu.bin`, `qcom/sm8250/a650_zap.mbn`.
- Audio: `qcom/sm8250/adsp.mbn`.

## Caveats

- Keep the Android storage partition; to go back to Android, power off, remove the card and pick
  the Android entry in OpenABL.
- Changing the boot topology means editing the `FDT` line in `extlinux.conf` on the first
  partition; the card layout stays the same.
- Do not `cp` the kernel into free clusters of an existing filesystem: the hash can match while
  OpenABL still fails to read the file. Reformat and write once instead, or clear the boot
  partition before every rewrite.
