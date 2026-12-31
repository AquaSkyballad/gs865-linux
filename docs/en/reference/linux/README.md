# Linux support

[简体中文](../../../zh/reference/linux/README.md)

## Board services

The UFS root includes the [board files](../../../../rootfs/payload/). Of the services below, the minimal SD image enables only USB serial.

| systemd service | Purpose |
| --- | --- |
| `gs865-usb-gadget` | Exposes `ttyGS0` over USB-C in device mode. `serial-getty` logs in as `root` automatically. This is separate from the [1.8 V debug UART](../hardware/serial.md). |
| `gs865-wifi-rebind` | Tries to bind the Wi-Fi device to `ath11k_pci` if it is still unbound after mounting the real root. |
| `gs865-bt-address` | Sets the Bluetooth address from `quec_bt_mac` on UFS `persist` before BlueZ starts. |
| `gs865-bt-bondable` | Enables pairing with `bluetoothctl pairable on`. Classic Bluetooth reconnection across boots also requires BlueZ to persist a LinkKey. |
| `gs865-audio` | Sets up WCD9385 audio routing. [Enable HDMI output manually](../../usage/README.md#hdmi). |

The GS865 sends HDMI audio over the primary I²S as 48 kHz, 16-bit, two-channel PCM, not through the DisplayPort mixer. HDMI uses MultiMedia2; the 3.5 mm jack uses MultiMedia1.

## Debian mirrors

`rootfs/gs865-rootfs.sh` defaults to `--region cn` (Tsinghua University TUNA). The examples below use `--region global` (official Debian mirrors), also suitable for GitHub-hosted runners. `--mirror` overrides the main and updates mirror; `--security-mirror` overrides the security mirror independently. The corresponding environment variables are `GS865_REGION`, `GS865_MIRROR` and `GS865_SECURITY_MIRROR`. Command-line options take precedence.

For a new root, `bootstrap` uses the main mirror and `config` writes the target's APT sources. Pass the same options to both stages if you run them separately. `--apply` and a standalone `packages` stage use the existing APT sources. Preview the selection with `--dry-run`:

```sh
rootfs/gs865-rootfs.sh --region global --target /mnt/gs865-root --stage bootstrap,config --dry-run
```

## Kernel and device tree

The script:

1. exports the commit in `kernel/base-commit` into `build/kernel/linux`, leaving the clone untouched;
2. applies the display and audio patches in [`kernel/patches/series`](../../../../kernel/patches/series) order;
3. starts from the arm64 defconfig, merges [`kernel/config/base.config`](../../../../kernel/config/base.config) and [`kernel/config/drivers.config`](../../../../kernel/config/drivers.config), and checks every requested option really took effect;
4. builds `gs865.dtb` from the upstream QRB5165 RB5 device tree plus [`board/gs865.dtsi`](../../../../board/gs865.dtsi);
5. builds `Image` and the modules, installs them into `artifacts/modules/`, and runs `depmod`.

`JOBS` sets the parallel job count and `CROSS_COMPILE` defaults to `aarch64-linux-gnu-`:

```sh
JOBS=8 CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh
```

The kernel version comes from the `LOCALVERSION=-gs865` the script passes, with
`CONFIG_LOCALVERSION_AUTO` off, so it reads `<upstream version>-gs865` (the current v7.2
baseline gives `7.2.0-gs865`) and never carries a build timestamp, a `git` hash or a feature
suffix. A new kernel version changes the name by itself; the script does not need editing.

## Rebuilding

A clean build always exports the pinned commit, applies the patches and merges the
configuration, so it costs a full compile. While iterating on files that already exist in
`build/kernel/linux`:

```sh
./scripts/build-kernel.sh --incremental
```

This reuses the sources, `.config` and object files as they are and only runs `make`. Patches
and edits under `kernel/config/` are **not** re-applied — those need a clean build. An
interrupted build is continued the same way.

A change to `kernel/patches/` or `kernel/config/` needs a clean build. Use one option at a time and save changes and artifacts first. Cleaning a linked directory also removes its target.

```sh
./scripts/build-kernel.sh --rebuild   # remove the build directory, then build again
./scripts/build-kernel.sh --clean     # remove the build directory only (manual use)
./scripts/build-kernel.sh --clean-all # also remove the upstream clone; next build re-clones
```

`Image` and its modules must come from the same build. For a kernel update, keep the original boot files and modules, install the new modules and run `depmod`. Keep the existing root filesystem and UUID.
