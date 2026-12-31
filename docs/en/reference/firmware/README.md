# Peripheral firmware

[简体中文](../../../zh/reference/firmware/README.md)

SD and UFS use the same firmware list. Debian 13 provides `firmware-atheros`, `firmware-qcom-soc` and `firmware-realtek` in the `non-free-firmware` component. Paths below are relative to `/lib/firmware/` on the target root:

- Ethernet: `rtl_nic/rtl8168h-2.fw`.
- Wi-Fi: `amss.bin`, `m3.bin` and `board-2.bin` under `ath11k/QCA6390/hw2.0/`. The board data must match the device.
- Bluetooth: `qca/htbtfw20.tlv`, `qca/htnv20.bin`.
- GPU: `qcom/a650_sqe.fw`, `qcom/a650_gmu.bin`, `qcom/sm8250/a650_zap.mbn`.
- Audio and compute DSPs: `qcom/sm8250/adsp.mbn`, `qcom/sm8250/cdsp.mbn`.
- Iris video codec: `qcom/vpu/vpu20_p4.mbn`.

## Installation and checks

The [UFS installer](../../../../rootfs/gs865-rootfs.sh) and [SD instructions](../../installation/sd.md) install these three Debian packages directly. The `verify` stage checks the 12 uncompressed files above for existence and nonzero size. To see which files drivers request and how loading proceeds, run on the running Debian system:

```sh
dpkg-query -W firmware-atheros firmware-qcom-soc firmware-realtek
journalctl -k -b | grep -Ei "firmware|ath11k|bluetooth|iris|adreno"
```

## Radio and board data

The [QCA6391](../hardware/network.md) uses the driver path `QCA6390/hw2.0`. Debian supplies Wi-Fi board data in `board-2.bin`. On factory UFS, `persist` holds calibration data and the Bluetooth address, and `bluetooth_a` contains Bluetooth firmware. Preserve these partitions during installation. The [board service](../linux/README.md#board-services) still reads the controller address from `persist`.
