# 上手步骤

[English](../en/getting-started.md)

本页是如何使用本仓库的路线图。

```
(1) 刷入 OpenABL                     installation/openabl.md
        │
        ▼
(2) 构建内核、设备树和模块                 installation/build.md
        │
        ├──► (3a) SD 卡路线 ────────────────────────────────────────┐
        │        启动文件在卡上，根是卡上的 root.img                 │
        │        installation/sd.md · installation/rootfs.md        │
        │                                                           │
        └──► (3b) 内部 UFS 路线 ────────────────────────────────────┤
                 启动文件放 UFS 上的 FAT 分区，                       │
                 根是同一 UFS 上的 ext4                              │
                 installation/ufs.md · installation/rootfs.md      │
                                                                   ▼
                                                          (4) 首次启动
                                                          (5) 核对功能
```

## (1) 刷入 OpenABL

OpenABL 取代厂商引导器，提供读取 `extlinux/extlinux.conf` 的启动菜单。必须最先做：
没有它，两条路线都起不来。

→ [刷入 OpenABL](installation/openabl.md) —— 里面有回退流程，刷之前先看那一节。

## (2) 构建

先构建两条路线共用的内核、设备树和模块。SD 卡路线可以直接制作 `init-sd`；UFS 路线要等根文件系统建好、取得 ext4 UUID 后，再制作配套的 `init-ufs`。

→ [构建](installation/build.md)

## (3a) SD 卡路线

最稳妥的起点：完全不碰内部存储，厂商系统还在，卡本身也能当救援盘。

→ [从 SD 卡启动](installation/sd.md)，根镜像按[根文件系统](installation/rootfs.md)制作。

## (3b) 内部 UFS 路线

**安装会覆盖 `userdata` 和 `vm-system_a`。** 先备份数据并准备好恢复工具。两条安装路线任选其一：

- 无需 SD 卡：在 Linux 主机上[构建 UFS 根镜像](installation/rootfs.md#构建-ufs-根镜像主机)，再按[fastboot 安装步骤](installation/ufs.md#用-fastboot-安装无需-sd-卡)打包、检查并刷写。
- 从 SD 卡启动 Debian：[在板上安装](installation/ufs.md#从-sd-卡安装板端)根系统，再写入配套的启动文件。

## (4) 首次启动

在 OpenABL 菜单里选入口。默认 `BootSource=AUTO` 会优先内部卷。

正常情况下按这个顺序出现：

1. HDMI 出内核日志，随后是登录提示(1080p60)；
2. 主机上出现一个 USB-C 串口(板子导出串口 gadget)；
3. 用 `rootfs/gs865-rootfs.sh` 新建的 UFS 系统会在 USB 串口自动以 `root` 登录，**首次登录必须改密**。看到 `Current password:` 时，输入初始密码（默认为 `gs865`，构建时可自定义）；看到 `New password:` 时，输入新密码并按提示确认。输入时屏幕不会回显。

手工用 `mmdebstrap` 制作的 SD 根镜像没有这个默认密码，请在制作时用 `passwd` 设置。UFS 脚本允许 `root` 通过 SSH 使用密码登录，请在接入不可信网络前完成改密。更改密码不会关闭串口自动登录。

串口排针与接线见[串口](reference/hardware/serial.md)。

## (5) 核对功能

各功能的具体情况见[特性状态](features.md)。

## 出问题时

| 现象 | 去哪看 |
| --- | --- |
| 上电后没有菜单 | [刷入 OpenABL](installation/openabl.md) 的回退一节 |
| 有菜单但起不来 | [从 SD 卡启动](installation/sd.md) 或[内部 UFS](installation/ufs.md) 的排错表 |
| 内核起来了但找不到根 | [根文件系统](installation/rootfs.md) |
| 起来了但没显示 | [从 SD 卡启动](installation/sd.md) 的注意事项 |
| 功能缺失 | [特性状态](features.md) |
