# Getting started

[简体中文](../zh/getting-started.md)

This page gives the order of operations. Each step links to the document that describes it;
nothing is repeated here.

```
(1) Flash OpenABL                     docs/en/flash-openABL.md
        │
        ▼
(2) Build kernel, device tree, initramfs, modules      docs/en/build.md
        │
        ├──► (3a) SD card route ─────────────────────────────────────┐
        │        boot files on the card, root is root.img on the card │
        │        docs/en/boot-from-sd.md · docs/en/rootfs.md         │
        │                                                            │
        └──► (3b) Internal UFS route ────────────────────────────────┤
                 boot files in a FAT partition on the UFS,          │
                 root is ext4 on the UFS                            │
                 docs/en/boot-from-ufs.md · docs/en/rootfs.md       │
                                                                    ▼
                                                          (4) First boot
                                                          (5) Check what works
```

## (1) Flash OpenABL

OpenABL replaces the vendor bootloader and provides the boot menu that reads
`extlinux/extlinux.conf`. Do this first: without it, neither route can boot Linux.

→ [Flashing OpenABL](flash-openABL.md) — includes the rollback procedure; read that part
before flashing.

## (2) Build

One build produces the kernel, the device tree, the module tree and the initramfs. Both routes
use the same kernel; only the initramfs variant differs.

→ [Build](build.md)

## (3a) SD card route

The safest way to start: the internal storage is left untouched, so the vendor system stays
available and the card doubles as a rescue medium.

→ [Boot from an SD card](boot-from-sd.md), with the root image built per
[Root filesystem](rootfs.md).

## (3b) Internal UFS route

No card involved: boot files live in a FAT partition on the UFS and the root is ext4 on the
same device. This replaces the vendor system.

Installing an internal root still needs a Debian booted from an SD card first; flashing it
directly over fastboot may be explored later.

→ [Boot from the internal UFS](boot-from-ufs.md) and the UFS section of
[Root filesystem](rootfs.md).

## (4) First boot

Pick the entry in the OpenABL menu. The default, `BootSource=AUTO`, prefers internal volumes.

What you should get, in this order:

1. HDMI shows the kernel log, then a login prompt (1080p60);
2. a USB-C console appears on the host (the board exposes a serial gadget);
3. the console gives a `root` login; the password is `gs865`, and it must be
   changed on that first login.

`openssh-server` is installed with the same default password, so SSH works out of
the box. Change it before the board leaves your desk: `passwd`. Nothing in this
repository ships an SSH key.

The UART header and its wiring are described in [serial](hardware/serial.md).

## (5) Check what works

→ [Feature status](features.md) — what is expected to work, what is explicitly untested, and
where the behaviour is narrower than the code suggests.

## If something fails

| Symptom | Where to look |
| --- | --- |
| No menu after power-on | [Flashing OpenABL](flash-openABL.md), rollback section |
| Menu appears, nothing boots | [Boot from an SD card](boot-from-sd.md) or [internal UFS](boot-from-ufs.md), troubleshooting tables |
| Kernel starts, root is missing | [Root filesystem](rootfs.md) |
| Boots, but no display | [Boot from an SD card](boot-from-sd.md), caveats |
| A feature is missing | [Feature status](features.md) |
