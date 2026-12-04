# Boot from an SD card

[简体中文](../zh/boot-from-sd.md)

This guide lists the files, patches and board-side services needed to boot Linux on the GS865 from an SD card. It assumes the device already runs [OpenABL](flash-openABL.md) and that the matching kernel and modules were built with the [build guide](build.md).

## Files from this repository

| Path | Purpose |
| --- | --- |
| [`board/gs865.dtsi`](../../board/gs865.dtsi) | Board device-tree fragment: four-lane DSI0, the fixed panel, the PMIC set, and the buses left disabled by default |
| [`kernel/base-commit`](../../kernel/base-commit) | Upstream baseline commit the build script exports |
| [`kernel/patches/series`](../../kernel/patches/series) | Patch application order |
| [`kernel/patches/0001-panel-simple-gs865-fixed-dsi.patch`](../../kernel/patches/0001-panel-simple-gs865-fixed-dsi.patch) | Adds the GS865 fixed-timing descriptor to `panel-simple` (1080p60 by default) |
| [`kernel/patches/0002-msm-dsi-clock-parents.patch`](../../kernel/patches/0002-msm-dsi-clock-parents.patch) | Exposes the DSI clock mux parent clocks; without it a rebuilt kernel leaves HDMI without a signal |
| [`kernel/patches/0003-asoc-sm8250-gs865-hdmi-audio.patch`](../../kernel/patches/0003-asoc-sm8250-gs865-hdmi-audio.patch) | HDMI audio over the primary MI2S |
| [`kernel/config/base.config`](../../kernel/config/base.config) | Configuration fragment over the arm64 defconfig |
| [`kernel/config/drivers.config`](../../kernel/config/drivers.config) | Extra driver configuration fragment |
| [`boot/init`](../../boot/init) | The initramfs `/init`: waits for the card, mounts `root.img`, switches root |
| [`boot/extlinux/extlinux.conf`](../../boot/extlinux/extlinux.conf) | Boot entry read by OpenABL (kernel, initramfs, device tree, cmdline) |
| [`scripts/build-kernel.sh`](../../scripts/build-kernel.sh) | Builds the kernel, modules and device tree |
| [`scripts/build-initramfs.sh`](../../scripts/build-initramfs.sh) | Packs the initramfs |

The patches apply in `series` order on top of the upstream version named by `base-commit`; this project also uses the same display and audio patches on 7.2.

## Build artifacts

| Artifact | Produced by | Goes to |
| --- | --- | --- |
| `Image` | `scripts/build-kernel.sh` | Root of the first SD card partition |
| `gs865.dtb` | same | Root of the first SD card partition |
| `initrd.gz` | `scripts/build-initramfs.sh` | Root of the first SD card partition |
| `modules/lib/modules/<kernel version>/` | same build as `Image` | `/lib/modules/` on the root filesystem |

The kernel and its modules must come from the same build; mismatched versions lose display, audio and network drivers after boot.

## SD card layout

Back up the card before partitioning or formatting, and keep the device's existing Android storage partition.

| Partition | Format | Contents |
| --- | --- | --- |
| First (boot) | FAT32, 4 KiB clusters | `Image`, `gs865.dtb`, `initrd.gz`, `extlinux/extlinux.conf` |
| Second (root filesystem) | exFAT | `root.img`, an ext4 filesystem image holding Debian arm64; see [Building the root filesystem](rootfs.md) |

Use an MBR partition table and mark the FAT32 partition active. Order matters: start from an empty partition and write `Image` first, then the device tree, initramfs and boot configuration. Text files on the card use LF line endings, and the file names and field names in `extlinux.conf` must match the repository copy exactly.

## Boot sequence

1. OpenABL reads `extlinux/extlinux.conf` from the first partition and loads `Image`, `initrd.gz` and `gs865.dtb`, with the cmdline `console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw`;
2. `root=/dev/ram0` means the initramfs provides the first root, so `boot/init` runs from it;
3. `boot/init` installs the BusyBox applets, mounts `proc`/`sys`/`dev`, and waits up to 40 seconds for the SD controller to expose `/dev/mmcblk0p2`;
4. it then tries the second partition as exFAT and ext4 and loop-mounts the `root.img` inside it on `/newroot`; the first partition as vfat is the fallback path;
5. on success it moves `/dev`, `/proc`, `/sys` and the mount backing `root.img` into the new root and executes `switch_root` to start Debian.

Any failing step prints `GS865 init: ...` and drops to a shell, which is what the serial console is for.

If the BOOT LED pulses in a steady heartbeat pattern, the boot succeeded.

## Troubleshooting

If the device fails to boot, format the boot partition on the SD card and write everything again.

## Board-side services

The repository carries no systemd units; the items below live on the board's root filesystem and are installed as needed. They are optional: the system boots without them, but loses the behaviour they provide.

| Unit or path | Purpose | Required |
| --- | --- | --- |
| `gs865-rtc-restore.service` | Restores the system clock from the PM8150 RTC counter at boot, before NTP takes over | Recommended: otherwise time jumps after every power loss |
| `systemd-timesyncd` | Network time once online (ships with Debian; must run after the RTC restore) | Recommended |

After installing the RTC service, compare `journalctl -b -u gs865-rtc-restore.service -u systemd-timesyncd -o short-monotonic` against `/sys/class/rtc/rtc0/since_epoch` to confirm the restore happens before NTP.

## Peripheral firmware

Install firmware into `/lib/firmware/` on the root filesystem. Generic files come from Debian firmware packages, board files from the vendor software:

- Ethernet: `rtl_nic/rtl8168h-2.fw` (Debian `firmware-realtek`).
- Wi-Fi: `amss.bin`, `m3.bin` and the matching board data under `ath11k/QCA6390/hw2.0/`.
- GPU: `qcom/a650_sqe.fw`, `qcom/a650_gmu.bin`, `qcom/sm8250/a650_zap.mbn`.
- Audio: `qcom/sm8250/adsp.mbn`.

## HDMI audio

The GS865 sends HDMI audio over the primary I²S as 48 kHz, 16-bit, two-channel PCM, not through the DisplayPort mixer. HDMI uses MultiMedia2; the 3.5 mm jack keeps MultiMedia1.

With the matching device tree and modules loaded, play a 48 kHz, 16-bit stereo WAV using `amixer` and `aplay` from `alsa-utils`:

```sh
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' on
aplay -D hw:CARD=GS865WCD9385,DEV=1 stereo-48k-s16.wav
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' off
```

HDMI routing is manual; the output does not switch by itself.

## Caveats

- Keep the Android storage partition; to go back to Android, power off, remove the card and pick the Android entry in OpenABL.
- Changing the boot topology means editing only the `FDT` line of `extlinux.conf` on the first partition, not the card layout.
- Do not `cp` a new kernel into the free clusters of an existing filesystem: on this card a hash-correct file was still unreadable by OpenABL, while a freshly formatted partition written in one go worked. Use the combined format-write-verify script, or clear the boot partition before every rewrite.
