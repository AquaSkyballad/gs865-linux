# 外设固件

[English](../../../en/reference/firmware/README.md)

SD 和 UFS 使用同一份固件清单。Debian 13 的 `non-free-firmware` 组件提供 `firmware-atheros`、`firmware-qcom-soc` 和 `firmware-realtek`。以下路径相对于目标根的 `/lib/firmware/`：

- 有线网络：`rtl_nic/rtl8168h-2.fw`。
- Wi-Fi：`ath11k/QCA6390/hw2.0/` 下的 `amss.bin`、`m3.bin` 和 `board-2.bin`。板级数据须匹配设备。
- 蓝牙：`qca/htbtfw20.tlv`、`qca/htnv20.bin`。
- GPU：`qcom/a650_sqe.fw`、`qcom/a650_gmu.bin`、`qcom/sm8250/a650_zap.mbn`。
- 音频与计算 DSP：`qcom/sm8250/adsp.mbn`、`qcom/sm8250/cdsp.mbn`。
- Iris 视频编解码：`qcom/vpu/vpu20_p4.mbn`。

## 安装与检查

[UFS 安装脚本](../../../../rootfs/gs865-rootfs.sh)和 [SD 制卡步骤](../../installation/sd.md)直接安装这三个 Debian 包。`verify` 阶段检查上面 12 个未压缩文件是否存在且非空。要看驱动实际请求的文件及加载结果，在运行中的 Debian 上执行：

```sh
dpkg-query -W firmware-atheros firmware-qcom-soc firmware-realtek
journalctl -k -b | grep -Ei "firmware|ath11k|bluetooth|iris|adreno"
```

## 无线芯片与板级数据

硬件是 [QCA6391](../hardware/network.md)，驱动使用 `QCA6390/hw2.0` 路径。Debian 的 `board-2.bin` 提供 Wi-Fi 板级数据。原厂 UFS 中，`persist` 保存设备校准数据和蓝牙地址，`bluetooth_a` 包含蓝牙固件。安装时保留这些分区，蓝牙服务仍从 `persist` 读取设备地址。见[板级服务](../linux/README.md#板级服务)。
