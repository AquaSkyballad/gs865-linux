# 为 GS865 构建

[English](../../en/installation/build.md)

这一步产出四样东西：内核 `Image`、设备树 `gs865.dtb`、initramfs、以及内核模块树。
两条启动路线用同一套内核与设备树，区别只在 initramfs 的版本和文件最终落到哪里：

- SD 卡：[从 SD 卡启动](sd.md)
- 内部 UFS：[从内部 UFS 启动](ufs.md)

## 准备构建主机

在 Debian、Ubuntu 或 WSL 上构建。用 WSL 时，仓库和构建目录都要放在 Linux 文件系统里
(例如 `~/`)，不要放 `/mnt/c` 这类 Windows 挂载点：那里很慢，还可能在权限或换行符上出错。

安装工具：

```sh
sudo apt install git make gcc bc bison flex libssl-dev libelf-dev \
    device-tree-compiler python3 kmod cpio gzip file util-linux e2fsprogs gcc-aarch64-linux-gnu
```

源码树加构建产物约 10 GB，预留更多空间更稳妥。

## 构建内核、设备树与模块

在仓库根目录运行。不带参数时所有东西都在仓库内部：上游 clone 放到 `build/upstream-linux`
(首次运行自动拉取)，构建目录是 `build/kernel`。clone 是浅的——按
[`kernel/base-tag`](../../../kernel/base-tag) 里的标签取深度 1，够 `git archive` 用，不必下整个历史。构建目录**必须尚不存在**——脚本拒绝覆盖
旧目录，方便重试时不打乱上一份产物。

```sh
./scripts/build-kernel.sh
```

路径是固定的，不接受位置参数。要把它们放到别处(比如另一块盘)，把路径换成符号链接，
脚本会顺着链接走：

```sh
mkdir -p /any/path/kernel
mv build/kernel/linux /any/path/kernel/        # 或者直接新建
rm -rf build/kernel && ln -s /any/path/kernel build/kernel
```

同理 `build/upstream-linux` 也可以链接到别处。链接指向的 clone 必须已存在并包含
[`kernel/base-commit`](../../../kernel/base-commit) 指定的提交。

脚本依次做这些事：

1. 把 `kernel/base-commit` 指定的提交导出到 `build/kernel/linux`，不动 clone；
2. 按 [`kernel/patches/series`](../../../kernel/patches/series) 的顺序打显示与音频补丁；
3. 从 arm64 defconfig 出发，合并 [`kernel/config/base.config`](../../../kernel/config/base.config) 与
   [`kernel/config/drivers.config`](../../../kernel/config/drivers.config)，并逐项校验配置真的落地；
4. 用上游 QRB5165 RB5 设备树加 [`board/gs865.dtsi`](../../../board/gs865.dtsi) 编出 `gs865.dtb`；
5. 编 `Image` 与模块，装到 `artifacts/modules/`，并跑 `depmod`。

`JOBS` 控制并行度，`CROSS_COMPILE` 默认 `aarch64-linux-gnu-`：

```sh
JOBS=8 CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh
```

内核版本由脚本传入的 `LOCALVERSION=-gs865` 决定，且关闭了 `CONFIG_LOCALVERSION_AUTO`，
所以读作 `<上游版本>-gs865`(当前 v7.2 基线是 `7.2.0-gs865`)，不会带构建时间、`git`
哈希或功能后缀。换内核版本时名字自己会变，脚本不用改。

### 增量构建

干净构建每次都会重新导出提交、打补丁、合并配置，所以是一次完整编译。如果只是改
`build/kernel/linux` 里已有的文件：

```sh
./scripts/build-kernel.sh --incremental
```

这种模式直接复用现有源码、`.config` 和目标文件，只跑 `make`。补丁与 `kernel/config/`
下的改动**不会**重新应用——那些要干净构建。构建被打断后也可以这样继续。

### 清理与重来

改过 `kernel/patches/` 或 `kernel/config/` 之后必须重新走一遍导出、打补丁、合并配置，
但不必重新下载内核源码：

```sh
./scripts/build-kernel.sh --rebuild   # 删掉构建目录，然后重新完整构建
./scripts/build-kernel.sh --clean     # 只删构建目录，不构建(手动操作)
./scripts/build-kernel.sh --clean-all # 连上游克隆一起删，下次会重新下载
```

构建目录 `build/kernel`(源码导出 + 目标文件 + 产物)与上游克隆
`build/upstream-linux` 路径固定。只删构建目录、保留克隆，是因为重新克隆要下一份
浅克隆的内核源码。若两者是指向别处的符号链接，`--clean` 会删掉链接指向的目录，
连同残留的空链接。

## 构建 initramfs

SD 版可以直接构建。**UFS 版要先准备好[根文件系统](rootfs.md)**，因为启动时要匹配 `userdata` 上的 ext4 文件系统 UUID，而不是 GPT 的 PARTUUID。仅更新内核时不用重新格式化。

两条路线都需要一份**静态链接的 arm64 BusyBox**。Debian 的 `busybox-static` 包里有：

```sh
mkdir -p build
sudo dpkg --add-architecture arm64 && sudo apt update
cd build && apt download busybox-static:arm64
cd ..
dpkg-deb -x build/busybox-static_*_arm64.deb build/busybox-arm64
cp build/busybox-arm64/usr/bin/busybox build/busybox-aarch64
```

`apt download` 需要先 `sudo dpkg --add-architecture arm64 && sudo apt update`；也可以直接从
Debian 镜像站下载同名 `.deb` 后解包。

然后按路线选 init：

```
initramfs
├── SD 路线   ./scripts/build-initramfs.sh -i init-sd          -> build/initrd-init-sd.gz
│             用 boot/init-sd：等卡、挂 root.img
└── UFS 路线  ./scripts/build-initramfs.sh -i init-ufs         -> build/initrd-init-ufs.gz
              用 boot/init-ufs：按 ext4 UUID 挂载内部 UFS 的 userdata
```

两份镜像只差这一个 init。

- 输入输出路径固定(`build/busybox-aarch64`、`build/initrd-<init>.gz`)，要换位置用符号链接；
- 已存在同名产物时**不覆盖**，要替换加 `-f`；
- 同样的输入两次构建字节一致(时间戳已归零)，便于比对；
- UFS 版用 `blkid` 读取 `build/root.img` 的 UUID。该文件必须是裸 ext4 镜像，不是整盘镜像或 Android sparse 文件。若同时设置了 `GS865_ROOTFS_UUID`，它必须与镜像一致。
- 没有镜像时，优先使用 `GS865_ROOTFS_UUID`，否则读取 `build/rootfs.uuid`。两者都没有时构建会失败。构建成功后，UUID 会保存在 `build/rootfs.uuid` 和 initramfs 的 `/rootfs.uuid` 中。不要跨设备混用缓存。
- 直接在板上安装根系统时，先在板上执行 `sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata`。在构建主机上输入输出的 UUID，重建 UFS 版：

```sh
read -r root_uuid
GS865_ROOTFS_UUID="$root_uuid" ./scripts/build-initramfs.sh -i init-ufs -f
```

把新生成的 `build/initrd-init-ufs.gz` 与同次内核构建的 `Image` 和 `gs865.dtb` 一起交给[内部 UFS 安装步骤](ufs.md)。

## 产物与去向

```
build/kernel/artifacts/
├── Image
├── gs865.dtb
└── modules/lib/modules/<内核版本>/
build/
├── initrd-init-sd.gz
└── initrd-init-ufs.gz
```

| 路线 | 启动分区放 | 根文件系统放 |
| --- | --- | --- |
| SD 卡 | `Image`、`gs865.dtb`、`initrd-init-sd.gz`(改名为 `initrd.gz`) | `modules/lib/modules/<版本>/` |
| 内部 UFS | `Image`、`gs865.dtb`、`initrd-init-ufs.gz`(改名为 `initrd.gz`) | `modules/lib/modules/<版本>/` |

`Image` 和模块必须出自同一次构建：版本对不上时，以模块形式提供的驱动(显示、音频、网络)
开机后就会消失。

## 常见问题

- **构建目录已存在**：脚本直接报错退出。删掉旧目录，或换一个新名字。
- **配置校验失败**：某个选项在当前内核里已不存在，或被依赖关系限制。按报错里的键名改
  `kernel/config/` 下的分片；不要删掉校验本身。
- **设备树没变化**：`gs865.dtb` 由 `board/gs865.dtsi` 生成，改完 `.dtsi` 必须重新构建；
  没有单独的 `make dtbs` 步骤。
- **在WSL的 `/mnt` 下构建**：慢很多，还容易因大小写、换行符或权限问题失败。挪到 Linux 文件系统。
