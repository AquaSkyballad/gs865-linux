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

### 5.2.1 Server login (SD and UFS)

The initial username and password are both `root` unless you set a custom password during configuration. Change the password on first login, before connecting to a network. At `Current password:`, enter the initial password. At `New password:`, enter a new password and confirm it. Input is not echoed. If a serial session goes straight to a shell, run `passwd` immediately.

> [!IMPORTANT]
> USB serial and the debug UART automatically log in as `root`, even after a password change. You can disable automatic login if needed.

### 5.2.2 Optional SSH setup

OpenSSH is installed but disabled. The image contains no SSH host keys. On each board, generate its own host keys and add your trusted client’s public key (one line) to `/root/.ssh/authorized_keys`. Never copy the client’s private key to the board. Root password login over SSH is disabled.

```sh
ssh-keygen -A
install -d -m 700 /root/.ssh
nano /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
ssh-keygen -lf /root/.ssh/authorized_keys && systemctl enable --now ssh.service
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

Compare the host key fingerprint with the one shown by your SSH client before accepting it.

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
