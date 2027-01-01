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

### 5.2.1 Server 登录（SD 和 UFS）

默认用户名和初始密码均为 `root`。若在配置阶段指定了自定义密码，以该密码为准。首次登录必须改密，完成后再接入网络。出现 `Current password:` 时输入初始密码，出现 `New password:` 时输入并确认新密码。输入密码时屏幕不会回显。若串口直接进入 shell，请立即执行 `passwd`。

> [!IMPORTANT]
> USB 串口和调试 UART 均自动登录 `root`，修改密码后仍然如此。如有必要，可自行禁用自动登录。

### 5.2.2 手动启用 SSH（可选）

OpenSSH 已安装但默认关闭，镜像不含 SSH 主机密钥。请在每台板上单独生成主机密钥，并将可信客户端的公钥（完整一行）加入 `/root/.ssh/authorized_keys`。不要把客户端私钥复制到板上。SSH 禁止使用密码登录 `root`。

```sh
ssh-keygen -A
install -d -m 700 /root/.ssh
nano /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
ssh-keygen -lf /root/.ssh/authorized_keys && systemctl enable --now ssh.service
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

首次连接时，在客户端核对板端显示的主机密钥指纹。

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
