# 系统恢复

[English](../../en/installation/recovery.md)

准备首次备份时，请从[安装指南第 1 节](../getting-started.md)开始。以下操作用于安装中断或需要回退的情况。

## fastboot 还能连接

- **擦除 Android 分区或写入 Debian 镜像中断：** 保留错误输出，停在 fastboot。检查线缆、供电与镜像，重新通过 `verify` 和 `check` 后，按[第 4.5～4.6 节](ufs.md#45-只读检查设备)重写同一对镜像。需要取回文件时，先用救援卡读取备份，避免继续覆盖数据。

> 清除双槽启动或恢复镜像后，单刷 `abl_a` 不能恢复 Android。若要恢复 Android，先导出 Debian 数据，核对原厂备份中的 `boot_a`、`boot_b`、`recovery_a`、`recovery_b` 和 `vm-system_a`，并准备匹配的原厂系统和 Android 数据分区。不要在仍需保留 Debian 根分区时恢复 Android 启动入口。

## 恢复原厂引导器

在主机上进入备份目录，用 `sha256sum -c SHA256SUMS` 验证备份。只连接目标 GS865，运行 `fastboot devices`，核对唯一设备后执行 `read -r serial`，输入第一列序列号。用 `fastboot -s "$serial" getvar current-slot` 确认当前槽为 `a`。

> [!CAUTION]
> 仅当安装时只改写了 `abl_a`，且 `abl_a.img` 是这台设备更换引导器前保存的 1 MiB 原厂备份时，才写回这个分区。

```sh
fastboot -s "$serial" flash abl_a abl_a.img
```

发送和写入均返回 `OKAY` 后再重启。恢复原厂 ABL 会移除该槽的 OpenABL 菜单；它只恢复引导器。若已安装 UFS Debian，还需恢复原系统分区及用户数据。

## 救援卡和 9008

OpenABL 的 `Auto` 优先读取内部卷。插入[启动 SD 卡](sd.md)不保证从卡启动，也不能用 USB 键盘强制选卡。登录后用 `findmnt -no SOURCE /` 确认根来自 `/dev/loopN`，否则不要按 SD 救援流程操作。检查 UFS 时先只读访问，按分区名识别目标。

如果上电后无菜单且主机检测不到 fastboot，先换数据线、检查电源。需要进入高通 EDL（9008）时，按[第 1.3～1.4 节](../getting-started.md#13-获取原厂-rom-和-firehose)准备 Firehose 并连接设备，然后使用[第 1.6 节](../getting-started.md#16-检查并保存备份)中的备份进行救砖。注意，官网 ROM 包中的 GPT 分区表可能与实际设备不符，直接刷入无法启动。