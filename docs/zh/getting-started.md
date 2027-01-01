# GS865 Linux 安装指南

[English](../en/getting-started.md)

先备份设备，再准备 OpenABL，最后在电脑上编译 Linux 内核、制作 Debian 13 系统镜像。**无论安装到 UFS 还是从 SD 卡启动，都需要电脑和 OpenABL。**

## 1. 安装前准备与备份

### 1.1 确认设备并导出数据

断电后核对主板丝印 **`AJX_V1.2_20220312`**。GS865、GT865L 和 CTF865 这些名称也会出现在不同配置的设备上，以主板编号为准。

趁原系统还能启动，先把个人文件和应用数据导出到电脑。要制作启动卡，也先把卡里的文件拷出来。

> [!IMPORTANT]
> 首次安装 OpenABL 会改写内部引导分区，即使只从 SD 卡启动也一样。部分 Fanconn 固件会启用硬件熔丝限制；解锁 bootloader 不等于允许替换 ABL。

### 1.2 准备电脑和工具

- **电脑：** 使用能联网、有管理员权限的 Debian 或 Ubuntu，Windows 下可使用 WSL (但本项目未在 WSL 测试过)。下文把这台电脑称为“主机”。内核源码和产物约占 10 GB，另为原厂 ROM、备份和系统镜像留出空间。
- **设备和线材：** 准备 12 V DC、5525 圆口电源（输出电流至少 1 A）和 USB-A 转 USB-C 数据线。用 HDMI 显示器登录 Debian 时另备 USB 键盘。
- **安装介质：** UFS 路线使用 fastboot，无需 SD 卡。要保留 Android，另备 microSD 卡和读卡器。

下面的操作在主机上执行。安装 USB、备份和引导器工具：

```sh
sudo apt update
sudo apt install git python3 usbutils adb fastboot curl
sudo apt install qdl
```

> [!NOTE]
> 这里用支持 `<read>` XML 的 `qdl` 读取 UFS。软件源没有这个包时，按 [qdl 项目说明](https://github.com/linux-msm/qdl)安装。Windows 可用 QFIL 连接 9008；WSL 下要先使用 `usbipd-win` 等工具把 USB 挂载到 WSL。后续命令需要使用能直接访问 USB、挂载 loop 设备的 Linux 主机。

备份工具随仓库提供。已有与本文版本一致的 `gs865-linux` 仓库时，直接进入它的根目录。第一次下载时执行：

```sh
cd "$HOME" &&
    git clone https://github.com/AquaSkyballad/gs865-linux.git &&
    cd gs865-linux
```

确认目录中有 `scripts/backup-ufs.py`。第 1 节余下的命令都在这个目录执行。

### 1.3 获取原厂 ROM 和 Firehose

打开 [AidLux 的 GS865 手册](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual)，进入[镜像下载](https://file.aidlux.com/files?folder_id=70a0ea9e)，下载与设备匹配的完整原厂 ROM（ZIP）。解压后搜索 `prog_firehose_ddr.elf`，这是 EDL 工具需要的 **Firehose 编程器**。

记下 `prog_firehose_ddr.elf` 的完整路径，第 1.5 节会用到。保留原厂 ZIP。脚本会生成只含读取操作的清单，备份时无需加载 ROM 里的 `rawprogram*.xml` 或 `patch*.xml`。

### 1.4 进入 EDL 模式

1. 关机并断开 GS865 电源。主机只连接这一台 GS865，数据线接 USB-C 调试口。
2. 按住后面板电源口左下方小孔内的 BOOT 开关，接通电源。电脑识别设备后松开开关。
3. 在主机上执行 `lsusb -d 05c6:9008`。确认只列出一个 `05c6:9008`。这是高通 EDL 模式，和后面用的 fastboot 是两种模式。

### 1.5 备份原厂分区

从设备上读取 6 个 UFS 逻辑单元（LUN 0～5）的主、备 GPT，再备份 **除 `userdata` 和 `super` 以外的所有分区**。这样可以保留两套引导器、固件、启动设置和设备校准数据，救援时能按分区取回原文件。

以 97 个分区的布局为例，主机需要保存 12 个 GPT 文件和 95 个分区镜像，合计约 2.17 GiB。建议预留至少 3 GiB 空间，实际镜像数量和大小由下方命令根据设备的 GPT 计算。

将 `--loader` 后面的示例路径换成解压得到的编程器路径。`--output` 指定仓库外的新目录，由脚本创建。已有同名目录时，换一个名字，保留原备份。

```sh
./scripts/backup-ufs.py backup \
    --loader "$HOME/gs865-rom/prog_firehose_ddr.elf" \
    --output "$HOME/gs865-backup"
```

1. 脚本先读取并校验分区表。`qdl` 读取结束后会让设备重启，终端显示 `GPT OK`、分区数量和所需空间。
2. 保持脚本运行。等设备重启后，按第 1.4 节让**同一台设备在同一个 USB 端口**再次进入 9008。可另开终端用 `lsusb -d 05c6:9008` 确认，再回到原终端按回车。
3. 脚本读取分区，检查镜像大小并生成 `SHA256SUMS`。看到 `Backup complete` 后再断开设备。

### 1.6 检查并保存备份

在主机上离线校验分区表、镜像清单、文件大小和 SHA256。这里的目录要和第 1.5 节的 `--output` 一致。

```sh
./scripts/backup-ufs.py verify "$HOME/gs865-backup"
```

看到 `Verified` 后，代表备份成功。
将整个目录复制到另一块盘。把命令中的路径换成副本目录，再校验一次。95 个分区加上 12 个 GPT 文件时，输出为 `Verified 107 files`。

如果读取中断或校验失败，先保留错误输出，解决问题后用新目录重新备份。校验通过后再刷写。

> [!NOTE]
> 备份不含 `userdata` 和 `super`。设备上的完整分区清单及布局见[分区表](reference/boot/partitions.md)。

> [!IMPORTANT]
> 备份包含设备地址、校准数据等不可再生的信息，可供这台设备通过 EDL 救援时使用。因此我们强烈建议把这份备份另存一份到其他存储介质作为副本，复制到其他位置后运行 `./scripts/backup-ufs.py verify "/path/to/backup"`，看到 `Verified` 代表备份副本有效。

## 2. 检查或安装 OpenABL

### 2.1 确认当前引导器

退出 EDL 后，只连接目标 GS865。若设备已在 fastboot 模式，直接查询设备。否则，根据当前运行的系统进入 fastboot：

- **Debian：** 在板端执行 `sudo systemctl reboot --reboot-argument=bootloader`。
- **原厂 Android：** 开启 USB 调试并授权主机后，在主机上执行 `adb reboot bootloader`。

[OpenABL 1.2 的启动菜单不响应 USB 键盘](reference/boot/README.md)，不能靠按住 Delete 进入 fastboot。

在主机上列出设备：

```sh
fastboot devices
```

确认只列出目标设备。执行下一行，输入第一列的完整序列号并按回车。后续命令使用同一个终端。

```sh
read -r serial
```

查询引导器信息：

```sh
fastboot -s "$serial" getvar product
fastboot -s "$serial" getvar version-bootloader
fastboot -s "$serial" getvar current-slot
fastboot -s "$serial" getvar unlocked
```

> 请将`$serial`替代为实际序列号。

记录当前槽位，按输出选择下一步：

- **已装 OpenABL：** 若显示 `product: OpenABL` 和 `version-bootloader: 1.2`，跳到第 3 节，无需重复刷写。其他版本先停止，不要直接降级。UFS 双镜像脚本还要求已解锁、双槽且当前槽为 `a`。
- **原厂引导器：** 以下示例适用于已解锁、当前槽为 `a` 且允许 fastboot 写入 `abl_a` 的设备。

> [!WARNING]
> 若无法确认槽位、引导器限制写入或只能通过 EDL 安装，先停在这里。第 1 节的 EDL 命令只用于读取备份。保留原槽位和 GPT，参见 [fastboot 排错](troubleshooting/README.md#fastboot)。

### 2.2 下载并校验 OpenABL 1.2

使用[上游 v1.2 发布页](https://github.com/OpenHandheldCollective/OpenABL/releases/tag/v1.2)的 **SM8250** 镜像。

在第 2.1 节的同一个终端中下载镜像和校验文件，先用固定的 SHA256 校验镜像，再核对上游校验文件：

```sh
mkdir -p "$HOME/gs865-openabl-v1.2" && cd "$HOME/gs865-openabl-v1.2" || exit 1
url=https://github.com/OpenHandheldCollective/OpenABL/releases/download/v1.2
abl=abl_signed-SM8250.elf
curl -fL "$url/$abl" -o "$abl" &&
    curl -fL "$url/$abl.sha256" -o "$abl.sha256" &&
    printf '%s  %s\n' '628dbff74f5b570b897c14725f2c36ff2ca5fe018998e2c248a3d15d906ccef9' "$abl" | sha256sum -c - &&
    sha256sum -c "$abl.sha256"
```

两次均显示 `abl_signed-SM8250.elf: OK` 才能继续。下载或校验失败时停止，不要刷写。

> [!WARNING]
> [OpenABL v1.4](https://github.com/OpenHandheldCollective/OpenABL/releases/tag/v1.4) 已移除本项目依赖的 `extlinux` 入口，不能用它替代 v1.2。

> [!NOTE]
> 如需自行构建，见[可选的源码构建](reference/boot/README.md#openabl-12)。

### 2.3 写入当前槽的 ABL

留在第 2.2 节的下载目录，重新核对设备、解锁状态、当前槽位和目标容量：

```sh
fastboot devices
fastboot -s "$serial" getvar unlocked
fastboot -s "$serial" getvar current-slot
fastboot -s "$serial" getvar partition-size:abl_a
```

> [!CAUTION]
> 本指南只写 `abl_a`，不要按上游通用说明同时写两个槽。确认只连接了第 2.1 节的设备、序列号一致、`unlocked: yes`、当前槽为 `a`、`abl_a` 为 1 MiB，且已按第 1.6 节校验备份并备好[恢复工具](installation/recovery.md)。保留 `abl_b`、`xbl` 和 `xbl_config`，刷写时保持供电和 USB 连接稳定。

```sh
fastboot -s "$serial" flash abl_a abl_signed-SM8250.elf
```

`Sending` 和 `Writing` 均显示 `OKAY`，并出现 `Finished` 后才重启。若失败，保留输出。无论能否进入 fastboot，都按[引导器恢复步骤](installation/recovery.md)处理。

### 2.4 检查引导器

```sh
fastboot -s "$serial" reboot bootloader
```

等设备重新连接后，重复 2.1 节的查询，确认 `product: OpenABL` 和 `version-bootloader: 1.2`。

## 3. 从源码构建 Linux

### 3.1 准备构建环境

接下来只用电脑。把仓库和构建目录放在 Linux 文件系统中，例如 `~/`。安装构建工具：

```sh
sudo apt update
sudo apt install git make gcc g++ libncurses-dev bc bison flex libssl-dev libelf-dev \
    device-tree-compiler python3 kmod cpio gzip file util-linux e2fsprogs gcc-aarch64-linux-gnu
```

### 3.2 回到源码目录

回到第 1.2 节获取的 `gs865-linux` 仓库。若使用其他路径，把下面的目录换成实际路径。

```sh
cd "$HOME/gs865-linux"
```

确认目录里有 `scripts/`、`boot/` 和 `rootfs/`。后面的构建命令都从这个目录运行。

**完整构建：** 完成 3.2 后可直接跳到 3.5 选择介质。第 4 节的完整构建命令会自动执行 3.3 和 3.4。以下两节仅供分步构建使用。

### 3.3 编译内核、设备树和模块

如有旧版 `build/`，请先卸载镜像，另存 `root.img`、`rootfs.uuid` 等需要保留的文件，再手动清空旧目录。工具不会自动迁移。首次构建将指定的 Linux 提交下载到 `build/cache/linux.git`。构建前 `build/kernel` 应不存在。可在命令前加 `JOBS=8` 限制并行任务数。见[构建配置与缓存](reference/linux/README.md#构建配置与缓存)。

```sh
./build.sh kernel
```

构建系统可能花费十到数十分钟不等，具体取决于你的电脑配置。

看到 `Artifacts:` 后，执行 `./build.sh verify-kernel`。脚本根据 `SHA256SUMS` 校验 `Image`、`gs865.dtb`、`kernel.release` 和 `modules/`，通过后输出内核版本。请整套保存 `build/kernel/artifacts/`。

### 3.4 准备 BusyBox

两条路线都需要静态链接的 arm64 BusyBox。在主机上安装 `debian-archive-keyring` 后，以普通用户运行构建命令。工具使用独立的 APT 索引，不修改主机软件源和外来架构设置。

```sh
sudo apt install debian-archive-keyring
./build.sh busybox --region cn
```

工具优先复用有效的 `build/busybox-aarch64`，其次从缓存包解压，缺少缓存时才下载。也可以自行在该路径提供静态链接的 arm64 可执行文件。

### 3.5 选择安装方式

只选一条路线。以普通用户运行构建命令，需要挂载和配置根镜像时会调用 sudo。两条路线完成后都会进入第 5 节“首次启动”。

| 第 4 节 | 适用情况 | 写入目标 |
| --- | --- | --- |
| [用 fastboot 安装到 UFS](installation/ufs.md) | 日常从内部存储启动，无需 SD 卡 | 清除双槽 Android 启动和恢复镜像，覆盖 `userdata` 和 `vm-system_a` |
| [制作启动 SD 卡](installation/sd.md) | 保留 Android、体验 Debian 或制作救援盘 | 格式化 SD 卡，启动文件和 Debian 都在卡上 |
