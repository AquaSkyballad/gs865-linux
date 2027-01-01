# Linux support

[简体中文](../../../zh/reference/linux/README.md)

## Board services

SD and UFS share one Debian Server package set and the same [board files](../../../../rootfs/payload/). Both include ALSA, PipeWire, WirePlumber and BlueZ. The default hostname is `gs865`, time zone `UTC` and locale `C.UTF-8`. No swap is configured. SMART tools and `unattended-upgrades` are installed, but the SMART daemon and unattended upgrades are disabled by default.

| systemd service | Purpose |
| --- | --- |
| `gs865-usb-gadget` | Exposes `ttyGS0` over USB-C in device mode. `serial-getty` logs in as `root` automatically. This is separate from the [1.8 V debug UART](../hardware/serial.md). |
| `gs865-wifi-rebind` | Tries to bind the Wi-Fi device to `ath11k_pci` if it is still unbound after mounting the real root. |
| `gs865-bt-address` | Sets the Bluetooth address from `quec_bt_mac` on UFS `persist` before BlueZ starts. |
| `gs865-rtc-anchor` | After network time sync, save UTC and the [RTC counter](../hardware/power.md#rtc). Restore system time before `systemd-timesyncd` starts, without writing to the RTC. |
| `gs865-audio` | Sets up WCD9385 audio routing. [Enable HDMI output manually](../../usage/README.md#hdmi). |

The GS865 sends HDMI audio over the primary I²S as 48 kHz, 16-bit, two-channel PCM, not through the DisplayPort mixer. HDMI uses MultiMedia2; the 3.5 mm jack uses MultiMedia1.

## Build settings and cache

Use [build.conf](../../../../build.conf) for the region, job count, cross compiler prefix and Debian suite. [sources.conf](../../../../sources.conf) contains the Linux repository and the Debian mirrors for each region. Copy only the sections and keys you want to override into an untracked `local.conf` next to these files. Command-line options override environment variables, then local settings, then defaults. Use `./build.sh config` to inspect the result. These files are INI data, not shell scripts.

Run `./build.sh fetch` to prepare Linux and BusyBox, or add `--offline` to require local inputs. This does not fetch a Debian root filesystem. The Linux cache is `build/cache/linux.git`. Set `GS865_LINUX_REPO` or pass `--linux-repo /path/to/linux` to use a read-only local repository. The required commit still comes from `kernel/base-commit`. BusyBox packages are cached by suite in `build/cache/busybox/`. The SD and UFS examples share `build/cache/apt/<suite>-arm64/` for arm64 Debian packages; package indexes still require network access. The cache is not part of the target system.

### Full builds

Run `./build.sh sd --region global` or `./build.sh ufs --region global` to create a fresh set of images. Add `--dry-run` to preview settings and output paths or `--check-host` to check dependencies for that target only. Use `--jobs 8` to limit parallelism on the first compile. Full builds require network access and do not accept cleanup, overwrite or flashing options.

Existing kernel artifacts are verified and reused as a set, not rebuilt automatically. The manifest cannot prove they match the current sources. Rebuild separately after changing the device tree, patches or configuration. Full builds stop if target outputs exist. To build in steps, prepare the kernel and BusyBox as in sections 3.3 and 3.4 of the installation guide, then follow this table. Retry from the failed step without rebuilding a verified root image. Packaging requires unused package output paths.

| Step | SD | UFS |
| --- | --- | --- |
| Root image | `./build.sh rootfs --target sd --region global` | `./build.sh rootfs --target ufs --region global` |
| Initramfs | `./build.sh initramfs --target sd` | `./build.sh initramfs --target ufs` |
| Pack | `./build.sh sd-boot pack` | `./scripts/fastboot-ufs.py pack` |
| Verify | `./build.sh sd-boot verify` | `./scripts/fastboot-ufs.py verify` |

### Root images

Both targets use debootstrap and the same Server configuration script. `./build.sh rootfs --target sd` produces `build/sd/root.img` for loop mounting. `--target ufs` produces `build/root.img` and `build/rootfs.uuid` for native ext4 boot. Both check the kernel bundle, install modules and run `e2fsck` after unmounting. These commands never flash the device. Run `--dry-run` to inspect settings or `--check-host` to check prerequisites. Set `image_size` in the `[rootfs]` section of `local.conf`, `GS865_IMAGE_SIZE` or `--image-size 8G` to change the initial size (default 6G). Allow enough space on the target for the full image.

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

### Reusing kernel artifacts

Copy the complete `build/kernel/artifacts/` directory into the same location in another checkout. No kernel source or object directory is required. Run `./build.sh verify-kernel` (or `python3 scripts/kernel_artifacts.py verify /path/to/artifacts`). The relative paths in `SHA256SUMS` also work with `sha256sum -c SHA256SUMS` inside the directory. The verifier also rejects unexpected files, symlinks and a mismatched module directory. Checksums detect accidental changes, not malicious replacements. UFS packaging compares the checksum list with the digest recorded in `/etc/gs865-kernel.sha256` when the modules were installed.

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

A change to `kernel/patches/` or `kernel/config/` needs a clean build. Use one option at a time and save changes and artifacts first. Cleaning refuses symlinks and unmanaged directories. `--clean-all` removes only the managed kernel tree and Linux Git cache, not BusyBox, Debian packages or root images.

```sh
./scripts/build-kernel.sh --rebuild   # remove the build directory, then build again
./scripts/build-kernel.sh --clean     # remove the build directory only (manual use)
./scripts/build-kernel.sh --clean-all # also remove the managed Linux Git cache
```

`Image` and its modules must come from the same build. For a kernel update, keep the original boot files and modules, install the new modules and run `depmod`. Keep the existing root filesystem and UUID.
