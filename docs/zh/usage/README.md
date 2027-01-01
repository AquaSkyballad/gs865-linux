# 使用与维护

[English](../../en/usage/README.md)

以下命令在**已登录的 GS865** 上运行。先[改好初始密码](../installation/first-boot.md)。SD 和 UFS 均包含 NetworkManager、BlueZ 和音频工具。

## 连接网络

插上网线后，查看连接状态和地址。已连接的接口显示 `connected` 或对应的本地化状态：

```sh
nmcli device status
ip -br address
```

要连接 Wi-Fi，先列出网络，再将命令中的 `SSID` 换成网络名。`--ask` 会提示输入密码，密码无需写进命令。

```sh
nmcli radio wifi on
nmcli device wifi list --rescan yes
nmcli --ask device wifi connect "SSID"
nmcli connection show --active
```

确认连接列表里有选中的网络，再用 `ip -br address` 查看地址。NetworkManager 会保存连接配置。

## 扫描蓝牙设备

让外设进入可发现状态。打开 `bluetoothctl`，依次输入 `power on`、`scan on`。看到设备名称后输入 `scan off` 停止扫描，`quit` 退出。

## HDMI

HDMI 路由需要手动打开。把 48 kHz、16 位、双声道 WAV 放在当前目录，文件名为 `stereo-48k-s16.wav`。先调低显示器或功放音量。第一条命令打开输出，最后一条关闭：

```sh
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' on
aplay -D hw:CARD=GS865WCD9385,DEV=1 stereo-48k-s16.wav
amixer -c GS865WCD9385 cset name='PRI_MI2S_RX Audio Mixer MultiMedia2' off
```

## 手动扩容 UFS 根文件系统

先备份文件并保持供电稳定。只在从 UFS 启动后执行。第一条命令只读检查，核对设备与 UUID 后，在第二条命令提示时输入 `GROW`。工具将 ext4 扩至现有 `userdata` 分区大小，不改 GPT、不格式化；从 SD 卡启动时会拒绝扩容。

```sh
gs865-grow-rootfs --check
gs865-grow-rootfs
df -h /
```

## 检查 Server 系统

把同版本仓库放在板上，在仓库根目录运行：

```sh
sudo rootfs/gs865-rootfs.sh --apply --stage verify
```

`--apply` 检查正在运行的系统。出现缺项时，先看[常见问题](../troubleshooting/README.md)和[固件清单](../reference/firmware/README.md)。需要补装时，在本地控制台确认 APT 已启用 `non-free-firmware`，再执行 `sudo rootfs/gs865-rootfs.sh --apply --stage packages,payload,net`。这会重新部署板级服务、更新网络配置并重启 NetworkManager，远程连接会中断。
