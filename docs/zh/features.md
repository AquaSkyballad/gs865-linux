# 特性状态

哪些功能可用、还缺什么，以及少数"代码支持但尚未验证"的部分。

## 启动

| 路线 | 状态 | 说明 |
| --- | --- | --- |
| SD 卡(OpenABL) | 可用 | 内核、initramfs、DTB 放在卡的 FAT 分区；根为卡上的 `root.img`。 |
| 内部 UFS(OpenABL) | 可用 | 内核、initramfs、DTB 放在 128 MiB、4096 字节逻辑扇区的 FAT16 分区；根为同一 UFS 上的 ext4 分区。 |

两条路线互相独立，在 ABL 里选择(内部路线见[从内部 UFS 启动](installation/ufs.md))。

## 根文件系统

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| Debian 13 (trixie) arm64 | 可用 | 运行在内部 UFS；`rootfs/` 可构建或补齐。 |
| Debian 12 (bookworm) | 已退役 | 曾是 SD 启动上的根，仅保留历史。 |

## 显示与图形

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| HDMI 输出 | 可用 | 只在 1920x1080@60 下验证过。 |
| 其他预设模式 | 未测 | 1080p90/120、720p60、1440p30/60/90/120、4K30/60 在模式表里，但没在接收端上测过。 |
| EDID 协商 | 不可用 | 硬件不支持，时序固定在 `board/gs865.dtsi` 与面板补丁里。 |
| Adreno 650(GPU) | 可用 | 用户态加速取决于根文件系统；内核侧已启用。 |
| Iris 视频解码 | 可用 | H.264 与 HEVC。 |

## 连接性

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| Wi-Fi(QCA6390，`ath11k_pci`) | 可用 | 需要在真实根挂载后重新 bind 驱动，根文件系统里有对应 unit。 |
| 蓝牙(BR/EDR) | 可用 | BD_ADDR 取自 UFS `persist` 分区；经典配对与 AVRCP 可用。 |
| 蓝牙 LE | 未测 | 没跑过任何 LE。 |
| 有线网络 | 可用 | 只测过已贴片的那一个口。 |
| USB-A 主机口 | 可用 | 经板上 HUB。 |
| USB-C | 仅串口 console | 后续可能推进DP/USB3功能。 |
| RS232 | 可用 | 调试 UART 与引出端口都能当 console，需要补元件。 |
| RS485 | 未实现 | 常见机型缺件。 |
| I2C 扩展口 | 已预备 | 控制器与 `i2c-dev` 已编入内核；设备树里还没有启用任何一条总线，因为该路要补的元件尚未明确。 |
| M.2 插槽(PCIe 2.0 x1 + USB) | 已预备 | NVMe 已编入内核；插槽尚未插卡验证。 |

### 蓝牙配对的持久化前提

配对必须落成 LinkKey，只有 `Paired: yes` 不算数。

`gs865-bt-bondable.service` 现在执行的是 `bluetoothctl pairable on`，
而 `Description` 里写的 "bondable" 只是意图、不是命令。若重启后配对丢失，
先查 `/var/lib/bluetooth/<控制器地址>/<设备地址>/info` 里有没有 `[LinkKey]`；
没有就说明当时控制器不在 bondable 状态，需要换成真正设置 bondable 的做法
(例如在有终端的环境里 `btmgmt bondable on`)。

## 音频

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| HDMI 立体声播放 | 可用 | 走 ASoC HDMI 后端。 |
| 3.5 mm 耳机播放 | 不可用 | 有爆音与底噪。 |
| 3.5 mm 麦克风 / line-in | 不可用 | 采集通路失败。 |
| 蓝牙耳机 A2DP 输出 | 不可用 | 音频图里还没有可用的 sink。 |

### HDMI 音频

GS865 通过主 I²S 向 HDMI 输出音频，48 kHz、16 位、双声道 PCM，不经 DisplayPort 混音器。HDMI 使用 MultiMedia2，3.5 mm 耳机继续使用 MultiMedia1。

用配套的设备树和模块启动后，用 `alsa-utils` 的 `amixer` 与 `aplay` 播放 48 kHz、16 位、双声道 WAV：

```sh
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' on
aplay -D hw:CARD=GS865WCD9385,DEV=1 stereo-48k-s16.wav
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' off
```

HDMI 路由需要手动打开，不会自动切换输出。

## SoC

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 温度传感器 | 部分可用 | 温度可读；频率尚未与温度联动。 |
| CPU 调频 | 可用 | `schedutil`。 |
| 挂起 / 唤醒 | 未测 | `mem` 已声明；电源键关机偶发"halt 但不断电"。 |
| NPU | 无计划 | — |

## 保持更新

特性状态只写在这里。`README.md` 只留摘要表并指向本文件，不要把细节复制到别处。
