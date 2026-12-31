# 5. First boot and login

[简体中文](../../zh/installation/first-boot.md)

## 5.1 Wait for automatic boot

OpenABL uses its existing settings at power-on. If a countdown appears, wait for the default entry to start. [OpenABL 1.2 on the GS865 does not respond to a USB keyboard](../reference/boot/README.md), so you cannot use it to switch boot media in the menu. After logging in to Debian, check the boot device in section 5.3.

| Target | Before powering on |
| --- | --- |
| Internal UFS | Remove any bootable SD card with the board powered off. `Auto` prefers internal volumes. |
| SD card | Insert the bootable card with the board powered off. If a bootable Linux installation exists on UFS, `Auto` gives it priority over the card. |

## 5.2 Log in and set a password

Use a keyboard with the HDMI display, or connect the USB-C data cable to a trusted computer. On a Linux host, use `ls /dev/ttyACM*` to identify the new port. Install `tio` with `sudo apt install tio`, run `tio /dev/ttyACM0` with the actual port name and press Enter.

### 5.2.1 UFS

**First login:** A new UFS system built with `rootfs/gs865-rootfs.sh` on the host or installed on the board defaults to user `root` and initial password `gs865`. The USB serial console logs in as `root` automatically. You must change the password on first login. At `Current password:`, enter the initial password. If you see `New password:` straight away, enter a new password and confirm it when prompted. Passwords are not echoed.

> [!IMPORTANT]
> If you set `--root-password` or `GS865_ROOTPW` during `config`, use that initial password. UFS allows password-based SSH login as `root`. Change the password before connecting to a network. USB serial autologin remains enabled.

### 5.2.2 SD card

Use `root` and the password set with `passwd` when building the card. The manual SD image has no UFS default password. The USB serial service installed in the card guide also logs in automatically.

## 5.3 Verify the boot device

On the board, run:

```sh
uname -r
findmnt -n -o SOURCE,FSTYPE,UUID /
```

The kernel release should match your build (`7.2.0-gs865` for Linux 7.2).

- **UFS:** The root is `ext4`. Its source matches `readlink -f /dev/disk/by-partlabel/userdata` and its UUID matches the one recorded at packaging or on-board installation. A fastboot installation retains the image filesystem size, 6 GiB in the example.
- **SD card:** The root is `/dev/loopN`. `findmnt /mnt/bootimg` shows the card partition holding `root.img`.

Continue to [networking and peripherals](../usage/README.md). For an unexpected boot device or a missing login prompt, see [troubleshooting](../troubleshooting/README.md).
