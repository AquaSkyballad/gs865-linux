# AidBox GS865 Linux 适配

[English](README.md)

为 AidBox GS865 提供运行 Linux 所需的板级配置、内核补丁和构建工具。GS865 基于 Qualcomm QCS8250，配备 8 GB 内存和 128/256 GB UFS 存储。

# ***在开始之前，你需要确保你的设备没有锁，因为本仓库的方案需要修改ABL/XBL，不仅仅要解 bootloader 锁。另外，Fanconn 的一些固件会启用熔断机制，这意味着你将无法修改设备！！！***

**[如何安装](docs/zh/getting-started.md)** · [功能支持情况](docs/zh/features.md)

## 其实也不一定叫 GS865

这个设备又名 GT865L (Fanconn)、CTF865 (机器上面的贴纸)

阿加犀官网文档见[此处](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual)。官网配图对不上，这是因为阿加犀的这个型号对应两个机型，本仓库面向的是所谓“阉割版”。
Fanconn官网文档见[此处](https://wiki.fanconn.com/docs/Industry-Solution-Boards/GT865-RB5/preface)。当然，这份文档对应的是“完整版”，本仓库面向的是 Fanconn 的 GT865L 。

唯一准确的辨识方法是看主板上面的编号，应为`AJX_V1.2_20220312`

> *你可以在一些电子广告牌里面找到它们*

## 文档导航

| 步骤 | 对应文档 |
| --- | --- |
| 第一次安装 | [备份、准备 OpenABL 和编译系统](docs/zh/getting-started.md) |
| 已完成构建，选择安装介质 | [安装到 UFS（覆盖原系统和用户数据）](docs/zh/installation/ufs.md) 或 [制作启动 SD 卡（保留 Android）](docs/zh/installation/sd.md) |
| 登录 Debian、确认从哪里启动 | [首次启动](docs/zh/installation/first-boot.md) |
| 连接网络、使用蓝牙、播放 HDMI 音频 | [使用与维护](docs/zh/usage/README.md) |
| 解决构建、刷写或启动问题 | [按现象排查](docs/zh/troubleshooting/README.md) · [恢复系统](docs/zh/installation/recovery.md) |
| 查接口和 PCB 装配情况 | [硬件概览](docs/zh/reference/hardware/README.md) · [硬件改装前检查](docs/zh/hardware-mods/README.md) |
| 了解系统如何工作 | [启动链与分区](docs/zh/reference/boot/README.md) · [外设固件](docs/zh/reference/firmware/README.md) · [Linux 适配](docs/zh/reference/linux/README.md) |


## Linux 适配情况与启动方法

### Linux 适配情况

| Linux 内核 | rootfs | 状态 |
| --- | --- | --- |
| 7.2 | Debian 13 | 目前最后验证过的版本，上游已 EOL；留作救援/研究镜像，不再加新功能 |
| 7.3 LTS | Debian 13(计划) | 当前上游 stable，下一步迁移目标 |

### 启动方法

| 启动方式 | 状态 | 说明 |
| --- | --- | --- |
| 从 SD 卡启动(OpenABL) | Linux 7.2，可用 | 可保留原安卓系统 |
| 原生 UFS 启动(OpenABL) | Linux 7.2，可用 | 覆盖安卓系统安装 Linux |
| UFS + NVME 启动(OpenABL) | 暂无计划，可行性未知 | 从 UFS 引导至主板 M.2 接口的 NVME SSD 启动 |
| 原生 UFS 启动(厂商 ABL) | 暂无计划 |  |

## 许可证

- 本项目原创代码采用 [MIT 许可证](LICENSES/MIT.txt)，文件另有说明的除外。
- 本项目原创文档，包括本 README，采用 [CC BY-SA 4.0 许可证](LICENSES/CC-BY-SA-4.0.txt)，文件另有说明的除外。
- 引用或修改的上游及第三方材料保留其原有许可证和版权声明，具体以相关文件及其来源说明为准。
