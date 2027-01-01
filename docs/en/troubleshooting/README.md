# Troubleshooting by symptom

[简体中文](../../zh/troubleshooting/README.md)

Find the step that stopped. Retry that step after addressing the cause. Keep the filesystems intact while diagnosing boot problems.

## Build failures

| Message | What to do |
| --- | --- |
| `Build directory already exists` | If compilation stopped after configuration, continue with `./scripts/build-kernel.sh --incremental`. After patch or config edits, save changes and [rebuild](../reference/linux/README.md#rebuilding). |
| Missing `busybox-aarch64` | [Extract arm64 busybox-static](../getting-started.md#34-prepare-busybox) and check the architecture and static linking with `file build/busybox-aarch64`. |
| `Exec format error` | On x86 install `qemu-user qemu-user-binfmt`. Check that `/proc/sys/fs/binfmt_misc/qemu-aarch64` is enabled and `flags:` includes `F`. Repeat `./rootfs/gs865-rootfs.sh --check-host`. |
| Release signature verification fails | Install `debian-archive-keyring` and `gpgv` on the host. Check the clock and mirrors, repeat the host check and build a fresh image. |
| Existing `root.img` or `Output already exists` | Move the old UFS image only when `sudo losetup -j "$PWD/build/root.img"` prints nothing. To keep another packaged pair, use `--images` with a new directory. |
| `missing or empty firmware` | Check the target’s `non-free-firmware` source and [firmware packages and paths](../reference/firmware/README.md). |

## Fastboot

- **`fastboot devices` lists nothing:** Check bootloader mode. Try a direct USB-A to USB-C data cable to the debug port. The rear BOOT switch enters 9008. For permission errors, configure Android USB device access on the host.
- **`check` rejects a device:** Connect only one GS865 and re-enter its serial. Check [OpenABL version, slot, download limit and partition sizes](../reference/boot/README.md#fastboot). If they differ, stop before writing and preserve the active slot and GPT.
- **Checksums or UUIDs differ:** Recover both images and `SHA256SUMS` from the same package and run `verify` with the matching checkout. For a source build, rebuild `init-ufs` using the final command in the [root image instructions](../installation/ufs.md#42-create-the-debian-13-image) and repack to a new directory.
- **Progress stalls:** A chunk can take several minutes. Keep power and USB connected until the command returns. On `FAILED` or interruption, save the output, stay in fastboot and follow [recovery](../installation/recovery.md).

## No menu at power-on

OpenABL can boot without showing a menu. [OpenABL 1.2 on the GS865 does not respond to a USB keyboard](../reference/boot/README.md), so Delete will not open the menu. To enter fastboot from Debian, run `sudo systemctl reboot --reboot-argument=bootloader` on the board. If fastboot is visible but the screen stays blank, try a monitor accepting 4K input. The factory boot display and Linux at 1080p60 use different [timings](../reference/hardware/display.md).

## A menu appears but Debian does not boot

| Symptom | First check |
| --- | --- |
| Still booting from SD or into Android | Check whether the SD card should be inserted or removed for [first boot](../installation/first-boot.md). `Auto` prefers internal volumes. A USB keyboard cannot switch boot sources. |
| `no standard boot entries` or unreadable `initrd.gz` | Check `extlinux/extlinux.conf` and file names. Check the [UFS boot volume format](../reference/boot/README.md). For SD, run `./build.sh sd-boot verify` and [restore the first partition](../installation/sd.md) instead of overwriting individual files and risking fragmentation. |
| `No bootable root.img found` | Check `root.img` at the top level of the second SD partition and compare its size with the host file. Use the SD `initrd.gz` on the first partition. |
| `UFS userdata ... not found` or `ambiguous UFS userdata` | Boot a rescue card. Check that the onboard UFS has a single `userdata` and compare the [filesystem UUIDs](../reference/boot/README.md#ufs). |
| `cannot mount the UFS root` | Boot a rescue card. With `userdata` unmounted, run `sudo e2fsck -fn /dev/disk/by-partlabel/userdata` for a read-only check. Back up data before repairs. |
| No USB login prompt | Press Enter after Debian starts and look for a new `ttyACM` port. Run `systemctl status gs865-usb-gadget.service` from the HDMI console. For SD, check the [serial setup](../installation/sd.md). |

## Missing devices after login

Compare `uname -r` and `ls /lib/modules` on the board. If several peripherals are missing, start by locating the modules built with the kernel.

- **No Wi-Fi adapter:** Check `nmcli device status`. Inspect [driver binding](../reference/linux/README.md#board-services) with `journalctl -b -u gs865-wifi-rebind.service`.
- **Bluetooth needs pairing after a reboot:** Check for a stable controller address in `bluetoothctl show` and inspect `bluetoothctl devices Paired`. See [address and pairing records](../reference/linux/README.md#board-services).
- **HDMI picture without sound:** Check the receiver volume and [enable the HDMI route](../usage/README.md#hdmi) with the specified WAV format.
- **UFS shows only 6 GiB:** Fastboot preserves the image size. Compare `df -h /` with `lsblk`, then [expand the filesystem manually](../usage/README.md#expand-the-ufs-root-filesystem).
