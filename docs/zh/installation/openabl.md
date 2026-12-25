# 刷入 OpenABL

[English](../../en/installation/openabl.md)

OpenABL 是带图形启动菜单的 ABL(Android bootloader)替代品，刷入 `abl` 分区。它只负责引导和菜单：显示由 XBL 初始化，OpenABL 使用 XBL 提供的 GOP 绘制菜单，自身不含显示驱动。

***进行任何刷写操作前，请一定记得先备份！！！***

## 前提

| 项目 | 要求 |
| --- | --- |
| Bootloader | 已解锁，允许刷写 `abl` 分区 |
| EDL工具 | 用于意外时救援 |
| 你自己的电脑 | 能运行 `fastboot`(Linux、WSL 或 Windows 均可) |
| 镜像 | 与 SoC 匹配的 OpenABL 构建产物(GS865 为 `sm8250`) |
| 备份 | 当前 `abl_a`/`abl_b` 的镜像，或厂商固件包里的 `abl.elf` |

关于EDL: EDL firehouse 可以在 [官网文档](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual)的[镜像下载](https://file.aidlux.com/files?folder_id=70a0ea9e)中下载的ZIP包中解压得到。包含 `prog_firehose_ddr.elf`(programmer)、`rawprogram*.xml`、`patch*.xml`、`gpt_main*.bin`/`gpt_backup*.bin` 等文件；主机侧还需 Firehose 加载工具(`fh_loader.exe`、`QSaharaServer.exe`，来自 Qualcomm QFIL/QPST)。主机后电源口左下角有一个小孔，里面是BOOT短接开关，用牙签/回形针按住开关上电即可进入EDL模式。

## 构建镜像

构建需要 Git、Docker 和网络(首次拉取 `ghcr.io/tianocore/containers/fedora-40-dev` 镜像)。在仓库根目录运行：

```sh
./build.sh sm8250
```

产物在 `build/out/abl_signed-SM8250.elf`，另有同名 `.sha256` 文件。

| 产物 | 大小(参考) |
| --- | --- |
| `abl_signed-SM8250.elf` | 约 520 KiB |
| `abl` 分区 | 1 MiB |

镜像小于分区，写入后分区剩余空间为 0。若工具要求按分区大小写入，可先补零到 1 MiB 再刷。

## 刷入(fastboot)

对应A/B设备，如果你担心切槽后回到旧ABL，那两个槽都要刷。
但是如果你确定不会切槽，刷你启动的槽位也行。
先确认当前槽：

```sh
fastboot getvar current-slot
```

然后刷写两个槽(可选)：

```sh
fastboot flash abl_a abl_signed-SM8250.elf
fastboot flash abl_b abl_signed-SM8250.elf
```

输出中两行 `OKAY`(`Sending` 与 `Writing`)和 `Finished` 表示成功。

## 刷入(设备内)

设备已经能从 SD 卡启动 Linux 时，也可以直接写分区，无需 fastboot。先按 GPT 分区名定位 `abl_a`(不同固件的设备名可能不同)：

```sh
lsblk -o NAME,SIZE,PARTLABEL | grep -w abl_a
```

写入前记录回读哈希，写入后再比对：

```sh
dd if=/dev/<abl_a> of=/tmp/abl-backup.img bs=1M
sha256sum /tmp/abl-backup.img
dd if=abl_signed-SM8250.elf of=/dev/<abl_a> bs=4096 conv=fsync
dd if=/dev/<abl_a> bs=4096 count=<镜像大小/4096> | sha256sum
sync
```

最后一条的哈希应与 `build/out/abl_signed-SM8250.elf.sha256` 一致。分区里多出来的零不影响加载。

## 校验

- fastboot 下 `getvar current-slot` 能返回槽位，说明 ABL 已能运行 fastboot。

## 菜单不会自己打开

菜单程序每次启动都会运行，但默认**直接引导**，不绘制界面。以下情况才会显示菜单：

| 触发方式 | 说明 |
| --- | --- |
| 按住 Delete 或音量减 | 需要 USB 键盘 |
| `fastboot reboot bootloader` | 重启进 fastboot 并显示菜单 |
| 启动失败 | 菜单打开并显示失败原因 |
| 引导条目选择器 | 配置了多条目和等待时间时 |

请注意，厂家XBL初始化HDMI时是按4K输出，OpenABL同样遵循该分辨率，所以如果你的显示器不支持4K可能看不到画面
*不过有办法修改厂家XBL，把分辨率改成1080P，具体如何修改待补充*

## 回退

刷回厂商 ABL(固件包里的 `abl.elf`)或此前备份的 `abl` 镜像即可：

```sh
fastboot flash abl_a abl.elf
fastboot flash abl_b abl.elf
```

设备内写入同理。回退后菜单消失，恢复厂商的 fastboot 行为。

## 注意

- 只写 `abl_a`/`abl_b`(1 MiB)。`xbl`/`xbl_config` 属于引导链更早的一级，写坏后设备不会进入 fastboot。
- 刷写期间不要断电。ABL 损坏的表现是上电后无 USB 反应，此时只能通过 EDL(9008)恢复。
