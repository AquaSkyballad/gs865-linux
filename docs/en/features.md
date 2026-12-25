# Feature status

What works, what is still missing, and the few areas where the behaviour is narrower
than the code suggests.

## Boot

| Route | State | Notes |
| --- | --- | --- |
| SD card (OpenABL) | Working | Kernel, initramfs and DTB on the card's FAT partition; root is `root.img` on the card. |
| Internal UFS (OpenABL) | Working | Kernel, initramfs and DTB on a 128 MiB FAT16 partition with 4096-byte logical sectors; root is an ext4 partition on the same UFS. |

The two routes are independent and are selected in ABL; the internal one is set up in [Boot from the internal UFS](installation/ufs.md). Neither initramfs falls back to
the other medium.

## Root filesystem

| Item | State | Notes |
| --- | --- | --- |
| Debian 13 (trixie) arm64 | Working | Runs from the internal UFS; `rootfs/` builds or refreshes it. |
| Debian 12 (bookworm) | Retired | Was the SD-card root; kept only as history. |

## Display and graphics

| Item | State | Notes |
| --- | --- | --- |
| HDMI output | Working | 1920x1080 at 60 Hz is the only mode verified on a sink. |
| Other preset modes | Untested | 1080p90/120, 720p60, 1440p30/60/90/120 and 4K30/60 are in the mode table but have not been measured. |
| EDID negotiation | Not used | Timings are fixed in `board/gs865.dtsi` and the panel patch. |
| Adreno 650 (GPU) | Working | Userspace acceleration depends on the root filesystem; the kernel side is enabled. |
| Iris video decoder | Working | H.264 and HEVC. AV1 is not claimed. |

## Connectivity

| Item | State | Notes |
| --- | --- | --- |
| Wi-Fi (QCA6390, `ath11k_pci`) | Working | Needs the driver rebound after the real root is mounted; a unit in the rootfs does that. |
| Bluetooth (BR/EDR) | Working | BD_ADDR comes from the UFS `persist` partition; classic pairing and AVRCP work. |
| Bluetooth LE | Untested | No LE profile has been exercised. |
| Ethernet | Working | One populated port. |
| USB-A host ports | Working | Through an on-board hub. |
| USB-C | Serial console only | The combo PHY's SuperSpeed lanes carry DisplayPort, so there is no USB 3.x. |
| RS232 | Working | Console on the debug UART and on the exposed port. |
| RS485 | Not implemented | Parts missing on common models. |
| I2C expansion | Prepared | Controllers and `i2c-dev` are built in; no bus is enabled in the device tree yet, because the header's parts are not populated. |
| M.2 slot (PCIe 2.0 x1) | Prepared | NVMe is built in; no card has been tested in the slot. |

### Bluetooth pairing has to become a LinkKey

A pairing only persists once it is stored as a LinkKey; `Paired: yes` on its own is not enough.

`gs865-bt-bondable.service` currently runs `bluetoothctl pairable on`, while its description
says "bondable" — that is the intent, not the command. If a pairing is gone after a reboot,
check `/var/lib/bluetooth/<controller>/<device>/info` for `[LinkKey]`; when it is missing the
controller was not bondable at pairing time, and the unit needs an approach that really sets it
(for example `btmgmt bondable on` from a session with a terminal).

## Audio

| Item | State | Notes |
| --- | --- | --- |
| HDMI stereo playback | Working | Through the ASoC HDMI backend. |
| 3.5 mm headphone playback | Not working | Pops and background noise. |
| 3.5 mm microphone / line-in | Not working | The capture path fails. |
| A2DP output to a headset | Not working | No usable sink in the audio graph yet. |

### HDMI audio

The GS865 sends HDMI audio over the primary I²S as 48 kHz, 16-bit, two-channel PCM, not through the DisplayPort mixer. HDMI uses MultiMedia2; the 3.5 mm jack keeps MultiMedia1.

With the matching device tree and modules loaded, play a 48 kHz, 16-bit stereo WAV using `amixer` and `aplay` from `alsa-utils`:

```sh
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' on
aplay -D hw:CARD=GS865WCD9385,DEV=1 stereo-48k-s16.wav
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' off
```

HDMI routing is manual; the output does not switch by itself. The boards in this project differ in gain: the HDMI path runs quieter than the headphone path, so check the sink's own volume before assuming there is no output.

## SoC

| Item | State | Notes |
| --- | --- | --- |
| Thermal sensors | Partly working | Temperatures are readable; frequency scaling is not linked to them yet. |
| CPU frequency scaling | Working | `schedutil`. |
| Suspend / resume | Untested | `mem` is advertised; power-key shutdown sometimes halts without cutting power. |
| NPU | Not planned | — |

## Keeping this file current

Feature state lives here. `README.md` keeps a short table and points here; do not
duplicate detail elsewhere.
