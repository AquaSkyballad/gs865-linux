# Getting started

[简体中文](../zh/getting-started.md)

This page gives the order of operations. Each step links to the document that describes it;
nothing is repeated here.

```
(1) Flash OpenABL                     installation/openabl.md
        │
        ▼
(2) Build the kernel, device tree and modules         installation/build.md
        │
        ├──► (3a) SD card route ─────────────────────────────────────┐
        │        boot files on the card, root is root.img on the card │
        │        installation/sd.md · installation/rootfs.md         │
        │                                                            │
        └──► (3b) Internal UFS route ────────────────────────────────┤
                 boot files in a FAT partition on the UFS,          │
                 root is ext4 on the UFS                            │
                 installation/ufs.md · installation/rootfs.md       │
                                                                    ▼
                                                          (4) First boot
                                                          (5) Check what works
```

## (1) Flash OpenABL

OpenABL replaces the vendor bootloader and provides the boot menu that reads
`extlinux/extlinux.conf`. Do this first: without it, neither route can boot Linux.

→ [Flashing OpenABL](installation/openabl.md) — includes the rollback procedure; read that part
before flashing.

## (2) Build

Build the kernel, device tree and modules shared by both routes first. For SD you can then build `init-sd`. For UFS, create the root filesystem first, then build `init-ufs` with its ext4 UUID.

→ [Build](installation/build.md)

## (3a) SD card route

The safest way to start: the internal storage is left untouched, so the vendor system stays
available and the card doubles as a rescue medium.

→ [Boot from an SD card](installation/sd.md), with the root image built per
[Root filesystem](installation/rootfs.md).

## (3b) Internal UFS route

**Installation overwrites `userdata` and `vm-system_a`.** Back up your data and prepare a recovery method first. Choose one installation route:

- Without an SD card: [build a UFS root image on a Linux host](installation/rootfs.md#building-a-ufs-root-image-on-the-host), then [pack, check and flash both images](installation/ufs.md#install-with-fastboot-no-sd-card).
- From Debian booted from SD: [install the root on the board](installation/ufs.md#install-from-sd-on-the-board), then write the matching boot files.

## (4) First boot

Pick the entry in the OpenABL menu. The default, `BootSource=AUTO`, prefers internal volumes.

What you should get, in this order:

1. HDMI shows the kernel log, then a login prompt (1080p60);
2. a USB-C console appears on the host (the board exposes a serial gadget);
3. on a new UFS system built with `rootfs/gs865-rootfs.sh`, the USB serial console logs in as `root` automatically. **You must change the password on first login.** At `Current password:`, enter the initial password (`gs865` unless overridden at build time). At `New password:`, enter a new password and confirm it when prompted. Passwords are not echoed.

An SD root built manually with `mmdebstrap` has no such default password. Set one with `passwd` when building it. The UFS script allows password-based SSH login as `root`. Change the password before connecting to an untrusted network. Changing it does not disable serial autologin.

The UART header and its wiring are described in [serial](reference/hardware/serial.md).

## (5) Check what works

→ [Feature status](features.md) — what is expected to work, what is explicitly untested, and
where the behaviour is narrower than the code suggests.

## If something fails

| Symptom | Where to look |
| --- | --- |
| No menu after power-on | [Flashing OpenABL](installation/openabl.md), rollback section |
| Menu appears, nothing boots | [Boot from an SD card](installation/sd.md) or [internal UFS](installation/ufs.md), troubleshooting tables |
| Kernel starts, root is missing | [Root filesystem](installation/rootfs.md) |
| Boots, but no display | [Boot from an SD card](installation/sd.md), caveats |
| A feature is missing | [Feature status](features.md) |
