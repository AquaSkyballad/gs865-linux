# Build for the GS865

[简体中文](../zh/build.md)

This step produces four things: the kernel `Image`, the device tree `gs865.dtb`, the initramfs `initrd.gz`, and the kernel module tree. Put them on an SD card and the device boots; the layout is in [Boot from an SD card](boot-from-sd.md).

## Set up the build host

Build on Debian, Ubuntu or WSL. On WSL, keep both the source checkout and the build directory on the Linux filesystem (for example `~/`), not on a Windows mount such as `/mnt/c`: it is slow there and may fail on permissions or line endings.

Install the tools:

```sh
sudo apt install git make gcc bc bison flex libssl-dev libelf-dev \
    device-tree-compiler python3 kmod cpio gzip file gcc-aarch64-linux-gnu
```

A source tree plus its build output takes about 10 GB; leave more room than that.

## Get the upstream source

The build script does not use a working tree: it runs `git archive` on the commit named in [`kernel/base-commit`](../../kernel/base-commit). So you need a Linux repository that contains that commit:

```sh
git clone --depth 1 --branch v7.2 https://github.com/torvalds/linux.git ../linux-7.2
```

Pick a tag or branch that contains the commit `kernel/base-commit` names. When the repository moves to a new kernel baseline, both have to change together.

## Build the kernel, device tree and modules

Run this from the root of the repository. The second argument is a build directory that **must not exist yet** (the script refuses to overwrite one, so retries never scramble an earlier set of artifacts):

```sh
./scripts/build-kernel.sh ../linux-7.2 ../gs865-build
```

The script:

1. exports the commit in `kernel/base-commit` into `../gs865-build/linux`, leaving your clone untouched;
2. applies the display and audio patches in [`kernel/patches/series`](../../kernel/patches/series) order;
3. starts from the arm64 defconfig, merges [`kernel/config/base.config`](../../kernel/config/base.config) and [`kernel/config/drivers.config`](../../kernel/config/drivers.config), and checks every requested option really took effect;
4. builds `gs865.dtb` from the upstream QRB5165 RB5 device tree plus [`board/gs865.dtsi`](../../board/gs865.dtsi);
5. builds `Image` and the modules, installs them into `artifacts/modules/`, and runs `depmod`.

`JOBS` sets the parallel job count and `CROSS_COMPILE` defaults to `aarch64-linux-gnu-`:

```sh
JOBS=8 CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh ../linux-7.2 ../gs865-build
```

The kernel version comes from the `LOCALVERSION=-gs865` the script passes, with `CONFIG_LOCALVERSION_AUTO` off, so it reads `<upstream version>-gs865` (the current v7.2 baseline gives `7.2.0-gs865`) and never carries a build timestamp, a `git` hash or a feature suffix. A new kernel version changes the name by itself; the script does not need editing.

HDMI output uses preset timings over four DSI lanes and defaults to 1080p60; 720p60 and 1080p60 have produced a picture. DRM mode switching is verified for 1440p30, 1440p59.95 and UHD 4K30, with acceptance on the display side still to do; the UHD 4K60 timing is in the preset table but the current DSI clock table filters it out. The build leaves the RB5 LT9611UXC driver disabled.

## Build the initramfs

You need a **statically linked arm64 BusyBox**. Debian's `busybox-static` package provides one:

```sh
apt download busybox-static:arm64
dpkg-deb -x busybox-static_*_arm64.deb /tmp/busybox-arm64
./scripts/build-initramfs.sh /tmp/busybox-arm64/usr/bin/busybox ../gs865-build/artifacts/initrd.gz
```

`apt download` needs `sudo dpkg --add-architecture arm64 && sudo apt update` first; alternatively download the same `.deb` from any Debian mirror and unpack it. The script packages BusyBox together with [`boot/init`](../../boot/init) into `initrd.gz`.

## Artifacts and where they go

Everything lands in `../gs865-build/artifacts/`:

| Artifact | Goes to |
| --- | --- |
| `Image` | Root of the SD card's boot partition |
| `gs865.dtb` | Same |
| `initrd.gz` | Same |
| `modules/lib/modules/<kernel version>/` | `/lib/modules/` on the root filesystem |

`Image` and its modules must come from the same build: if the versions disagree, the drivers shipped as modules (display, audio, network) go missing after boot.

## Common problems

- **The build directory already exists**: the script stops with an error. Remove the old directory or use a new name.
- **The configuration check fails**: an option no longer exists in this kernel version or is limited by a dependency. Fix the fragments under `kernel/config/` for the key named in the error; do not remove the check.
- **The device tree did not change**: `gs865.dtb` is generated from `board/gs865.dtsi`, so rebuild after editing the `.dtsi`; there is no separate `make dtbs` step.
- **Building under `/mnt`**: much slower, and case, line-ending or permission problems can break it. Move to the Linux filesystem.
