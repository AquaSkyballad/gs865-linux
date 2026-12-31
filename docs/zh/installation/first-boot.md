# 5. 首次启动与登录

[English](../../en/installation/first-boot.md)

## 5.1 等待自动启动

上电后，OpenABL 按已有配置启动。若显示启动项倒计时，等待默认项自动启动。[GS865 上的 OpenABL 1.2 不响应 USB 键盘](../reference/boot/README.md)，无法在菜单中用键盘切换启动介质。进入 Debian 后，在第 5.3 节核对实际启动介质。

| 目标介质 | 开机前的准备 |
| --- | --- |
| 内部 UFS | 若插有启动 SD 卡，关机后取出。`Auto` 优先从内部卷启动。 |
| SD 卡 | 关机后插入启动卡。若内部已有可启动的 Linux，`Auto` 不会优先从卡启动。 |

## 5.2 登录并设置密码

可以在 HDMI 屏幕上用键盘登录，也可以用 USB-C 数据线连到可信主机。Linux 主机上用 `ls /dev/ttyACM*` 找到新出现的串口，用 `sudo apt install tio` 安装串口工具后运行 `tio /dev/ttyACM0`（换成实际端口），按回车。

### 5.2.1 UFS

**首次登录：** 用 `rootfs/gs865-rootfs.sh` 新建的 UFS 系统（主机预制或板端安装）默认用户名为 `root`，初始密码为 `gs865`。USB 串口会自动以 `root` 登录，首次登录必须改密。若提示 `Current password:`，输入初始密码；若直接提示 `New password:`，输入新密码，再按提示确认。输入密码时屏幕不会回显。

> [!IMPORTANT]
> 若在 `config` 阶段指定了 `--root-password` 或 `GS865_ROOTPW`，使用自定义初始密码。UFS 系统允许 `root` 通过 SSH 使用密码登录，先完成改密再接入网络。改密后 USB 串口仍会自动登录。

### 5.2.2 SD 卡

使用 `root` 和制卡时用 `passwd` 设置的密码。手工制作的 SD 镜像没有 UFS 的初始密码。按制卡步骤装好 USB 串口服务后，串口也会自动登录。

## 5.3 核对启动结果

在板端执行：

```sh
uname -r
findmnt -n -o SOURCE,FSTYPE,UUID /
```

内核版本应与构建结果一致（Linux 7.2 对应 `7.2.0-gs865`）。

- **UFS：** 根为 `ext4`，源设备与 `readlink -f /dev/disk/by-partlabel/userdata` 输出一致，UUID 与打包或板端安装时记录的值相同。fastboot 安装后，文件系统保持镜像大小，示例为 6 GiB。
- **SD 卡：** 根为 `/dev/loopN`，用 `findmnt /mnt/bootimg` 可以看到承载 `root.img` 的卡分区。

确认无误后，继续[连接网络和使用外设](../usage/README.md)。启动介质不对或没有登录提示时，见[排错](../troubleshooting/README.md)。
