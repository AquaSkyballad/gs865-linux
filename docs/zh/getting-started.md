# 上手步骤

[English](../en/getting-started.md)

本页是如何使用本仓库的路线图。

```
(1) 刷入 OpenABL                     docs/zh/flash-openABL.md
        │
        ▼
(2) 构建内核、设备树、initramfs、模块      docs/zh/build.md
        │
        ├──► (3a) SD 卡路线 ────────────────────────────────────────┐
        │        启动文件在卡上，根是卡上的 root.img                 │
        │        docs/zh/boot-from-sd.md · docs/zh/rootfs.md        │
        │                                                           │
        └──► (3b) 内部 UFS 路线 ────────────────────────────────────┤
                 启动文件放 UFS 上的 FAT 分区，                       │
                 根是同一 UFS 上的 ext4                              │
                 docs/zh/boot-from-ufs.md · docs/zh/rootfs.md      │
                                                                   ▼
                                                          (4) 首次启动
                                                          (5) 核对功能
```

## (1) 刷入 OpenABL

OpenABL 取代厂商引导器，提供读取 `extlinux/extlinux.conf` 的启动菜单。必须最先做：
没有它，两条路线都起不来。

→ [刷入 OpenABL](flash-openABL.md) —— 里面有回退流程，刷之前先看那一节。

## (2) 构建

一次构建同时产出内核、设备树、模块树和 initramfs。两条路线共用同一套内核，
只有 initramfs 的版本不同。

→ [构建](build.md)

## (3a) SD 卡路线

最稳妥的起点：完全不碰内部存储，厂商系统还在，卡本身也能当救援盘。

→ [从 SD 卡启动](boot-from-sd.md)，根镜像按[根文件系统](rootfs.md)制作。

## (3b) 内部 UFS 路线

启动文件放在 UFS 上的 FAT 分区，根是同一设备上的 ext4。这条会覆盖厂商系统。

目前要安装 UFS 根，仍需要先从 SD 启动一个 Debian。后续可能探索直接通过fastboot刷入的方法。

→ [从内部 UFS 启动](boot-from-ufs.md)，以及[根文件系统](rootfs.md)里的 UFS 一节。

## (4) 首次启动

在 OpenABL 菜单里选入口。默认 `BootSource=AUTO` 会优先内部卷。

正常情况下按这个顺序出现：

1. HDMI 出内核日志，随后是登录提示(1080p60)；
2. 主机上出现一个 USB-C 串口(板子导出串口 gadget)；
3. 控制台给出 `root` 登录；默认密码 `gs865`，**首次登录必须修改**。

`openssh-server` 用同一个默认密码装好，所以 SSH 开箱可用。设备安装完后请先
`passwd` 改掉。

串口排针与接线见[串口](hardware/serial.md)。

## (5) 核对功能

各功能的具体情况见[特性状态](features.md)。

## 出问题时

| 现象 | 去哪看 |
| --- | --- |
| 上电后没有菜单 | [刷入 OpenABL](flash-openABL.md) 的回退一节 |
| 有菜单但起不来 | [从 SD 卡启动](boot-from-sd.md) 或[内部 UFS](boot-from-ufs.md) 的排错表 |
| 内核起来了但找不到根 | [根文件系统](rootfs.md) |
| 起来了但没显示 | [从 SD 卡启动](boot-from-sd.md) 的注意事项 |
| 功能缺失 | [特性状态](features.md) |
