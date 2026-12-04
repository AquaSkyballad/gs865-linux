# 构建 GS865 内核与启动文件

[English](../en/build.md)

这一步产出四样东西：内核 `Image`、设备树 `gs865.dtb`、initramfs `initrd.gz`、内核模块目录。把它们放到 SD 卡上就能启动，布局见[从 SD 卡启动](boot-from-sd.md)。

## 准备构建环境

在 Debian、Ubuntu 或 WSL 中构建。使用 WSL 时，源码和构建目录都要放在 Linux 文件系统（如 `~/`）里，不要放在 `/mnt/c` 之类的 Windows 挂载点上：那里既慢，也可能因为权限或换行问题编译失败。

安装工具：

```sh
sudo apt install git make gcc bc bison flex libssl-dev libelf-dev \
    device-tree-compiler python3 kmod cpio gzip file gcc-aarch64-linux-gnu
```

整个源码树加构建产物约 10 GB，预留更多空间更稳妥。

## 准备上游源码

构建脚本不直接用工作树，它按 [`kernel/base-commit`](../../kernel/base-commit) 里的提交做 `git archive`。所以需要一个包含该提交的 Linux 源码仓库：

```sh
git clone --depth 1 --branch v7.2 https://github.com/torvalds/linux.git ../linux-7.2
```

`--branch` 要选包含 `kernel/base-commit` 所指提交的标签或分支。仓库升级内核基线时，这两处要一起改。

## 构建内核、设备树与模块

在仓库根目录运行，第二个参数是**尚不存在**的构建目录（脚本拒绝覆盖旧目录，方便重试时不打乱上一份产物）：

```sh
./scripts/build-kernel.sh ../linux-7.2 ../gs865-build
```

脚本依次做这些事：

1. 把 `kernel/base-commit` 指定的提交导出到 `../gs865-build/linux`，不动你的 clone；
2. 按 [`kernel/patches/series`](../../kernel/patches/series) 顺序应用显示与音频补丁；
3. 以 arm64 defconfig 为底，合并 [`kernel/config/base.config`](../../kernel/config/base.config) 与 [`kernel/config/drivers.config`](../../kernel/config/drivers.config)，并逐项校验请求的配置确实生效；
4. 用上游 QRB5165 RB5 设备树加 [`board/gs865.dtsi`](../../board/gs865.dtsi) 生成 `gs865.dtb`；
5. 编译 `Image` 与模块，把模块装到 `artifacts/modules/` 并执行 `depmod`。

可用 `JOBS` 控制并行任务数，`CROSS_COMPILE` 默认是 `aarch64-linux-gnu-`。例如：

```sh
JOBS=8 CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh ../linux-7.2 ../gs865-build
```

内核版本号由脚本传入的 `LOCALVERSION=-gs865` 决定，`CONFIG_LOCALVERSION_AUTO` 也是关闭的，所以版本号形如 `<上游版本>-gs865`（当前基线 v7.2 对应 `7.2.0-gs865`），不会带构建时间、`git` 哈希或功能后缀。换内核版本时名字随之变化，不需要改脚本。

HDMI 通过四通道 DSI 输出，使用预设时序，默认 1080p60；720p60 与 1080p60 已确认出图。1440p30、1440p59.95 与 4K UHD 30 Hz 的 DRM 切换已验证，显示器侧验收待补；4K UHD 60 Hz 时序在预设表里，但当前 DSI 时钟表会过滤这一档。构建不启用 RB5 的 LT9611UXC 驱动。

## 构建 initramfs

需要 **arm64 的静态链接 BusyBox**。可以从 Debian 的 `busybox-static` 软件包取：

```sh
apt download busybox-static:arm64
dpkg-deb -x busybox-static_*_arm64.deb /tmp/busybox-arm64
./scripts/build-initramfs.sh /tmp/busybox-arm64/usr/bin/busybox ../gs865-build/artifacts/initrd.gz
```

`apt download` 需要先 `sudo dpkg --add-architecture arm64 && sudo apt update`；也可以直接从 Debian 镜像站下载同名 `.deb` 后解包。脚本会把 BusyBox 和 [`boot/init`](../../boot/init) 一起打包成 `initrd.gz`。

## 产物与去向

`../gs865-build/artifacts/` 里就是全部产物：

| 产物 | 放到哪里 |
| --- | --- |
| `Image` | SD 卡启动分区的根目录 |
| `gs865.dtb` | 同上 |
| `initrd.gz` | 同上 |
| `modules/lib/modules/<内核版本>/` | 根文件系统的 `/lib/modules/` |

`Image` 与模块必须来自同一次构建：版本号对不上时，显示器、音频、网络这些以模块形式提供的驱动会在启动后缺失。

## 常见问题

- **构建目录已存在**：脚本会直接报错退出。删掉旧目录，或换一个新名字。
- **配置校验失败**：说明某个配置项在当前内核版本里不存在或被依赖限制。按报错里的键名改 `kernel/config/` 下的片段，不要去掉校验。
- **设备树没生成新节点**：`gs865.dtb` 由 `board/gs865.dtsi` 生成，改 `.dtsi` 后重新构建即可，不需要单独跑 `make dtbs`。
- **在 `/mnt` 下构建**：会慢很多，也可能因大小写/换行/权限问题失败，请换到 Linux 文件系统内。
