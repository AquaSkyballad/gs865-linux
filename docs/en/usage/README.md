# Using and maintaining Debian

[简体中文](../../zh/usage/README.md)

Run these commands **on the GS865 after login**. [Change the initial password](../installation/first-boot.md) first. The UFS system includes NetworkManager, BlueZ and ALSA tools. The minimal SD system uses NetworkManager but needs separate Bluetooth and board service setup.

## Connect to a network

Connect the Ethernet cable and check the connection state and address. Look for `connected` or its localised equivalent:

```sh
nmcli device status
ip -br address
```

For Wi-Fi, list the networks and replace `SSID` with the network name. `--ask` prompts for the password so it stays out of the command.

```sh
nmcli radio wifi on
nmcli device wifi list --rescan yes
nmcli --ask device wifi connect "SSID"
nmcli connection show --active
```

Check that the selected network appears in the active list, then run `ip -br address` for its address. NetworkManager saves the connection profile.

## Scan for Bluetooth devices

Make the peripheral discoverable. On UFS, open `bluetoothctl` and enter `power on`, then `scan on`. When the device appears, enter `scan off` and `quit`.

## HDMI

HDMI routing is manual. Place a 48 kHz, 16-bit stereo WAV named `stereo-48k-s16.wav` in the current directory. Lower the monitor or amplifier volume first. The first command enables the output and the last disables it:

```sh
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' on
aplay -D hw:CARD=GS865WCD9385,DEV=1 stereo-48k-s16.wav
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' off
```

## Check the UFS system

With a matching checkout on the board, run this from its root:

```sh
sudo rootfs/gs865-rootfs.sh --apply --stage verify
```

`--apply` targets the running system. For missing items, see [troubleshooting](../troubleshooting/README.md) and the [firmware list](../reference/firmware/README.md). To restore packages and services, use a local console, enable `non-free-firmware` in the existing APT sources and run `sudo rootfs/gs865-rootfs.sh --apply --stage packages,payload,net`. This redeploys board services, updates network configuration and restarts NetworkManager, interrupting remote connections.
