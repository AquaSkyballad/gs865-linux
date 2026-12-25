# Build for the GS865

[简体中文](../../zh/installation/build.md)

This produces four things: the kernel `Image`, the device tree `gs865.dtb`, the initramfs, and
the kernel module tree. Both boot routes use the same kernel and device tree; they differ in
the initramfs variant and in where the files end up:

- SD card: [Boot from an SD card](sd.md)
- Internal UFS: [Boot from the internal UFS](ufs.md)

## Set up the build host

Build on Debian, Ubuntu or WSL. On WSL, keep the checkout and the build directory on the Linux
filesystem (for example `~/`), not on a Windows mount such as `/mnt/c`: it is slow there and may
fail on permissions or line endings.

Install the tools:

```sh
sudo apt install git make gcc bc bison flex libssl-dev libelf-dev \
    device-tree-compiler python3 kmod cpio gzip file util-linux e2fsprogs gcc-aarch64-linux-gnu
```

A source tree plus its build output takes about 10 GB; leave more room than that.

## Build the kernel, device tree and modules

Run this from the root of the repository. Without arguments the script keeps everything inside
the repository: the upstream clone goes to `build/upstream-linux` (created on the first run) and
the build to `build/kernel`. The clone is shallow — it takes the tag in
[`kernel/base-tag`](../../../kernel/base-tag) at depth 1, which is enough for `git archive` and avoids
downloading the whole history. The build directory **must not exist yet** — the script refuses to
overwrite one, so retries never scramble an earlier set of artifacts.

```sh
./scripts/build-kernel.sh
```

The paths are fixed; the script takes no positional arguments. To keep them elsewhere (another
disk, for instance), replace the path with a symlink and the script will follow it:

```sh
mkdir -p /any/path/kernel
mv build/kernel/linux /any/path/kernel/        # or start empty
rm -rf build/kernel && ln -s /any/path/kernel build/kernel
```

The same applies to `build/upstream-linux`. A linked clone must already exist and contain the
commit named in [`kernel/base-commit`](../../../kernel/base-commit).

The script:

1. exports the commit in `kernel/base-commit` into `build/kernel/linux`, leaving the clone untouched;
2. applies the display and audio patches in [`kernel/patches/series`](../../../kernel/patches/series) order;
3. starts from the arm64 defconfig, merges [`kernel/config/base.config`](../../../kernel/config/base.config) and [`kernel/config/drivers.config`](../../../kernel/config/drivers.config), and checks every requested option really took effect;
4. builds `gs865.dtb` from the upstream QRB5165 RB5 device tree plus [`board/gs865.dtsi`](../../../board/gs865.dtsi);
5. builds `Image` and the modules, installs them into `artifacts/modules/`, and runs `depmod`.

`JOBS` sets the parallel job count and `CROSS_COMPILE` defaults to `aarch64-linux-gnu-`:

```sh
JOBS=8 CROSS_COMPILE=aarch64-linux-gnu- ./scripts/build-kernel.sh
```

The kernel version comes from the `LOCALVERSION=-gs865` the script passes, with
`CONFIG_LOCALVERSION_AUTO` off, so it reads `<upstream version>-gs865` (the current v7.2
baseline gives `7.2.0-gs865`) and never carries a build timestamp, a `git` hash or a feature
suffix. A new kernel version changes the name by itself; the script does not need editing.

### Incremental builds

A clean build always exports the pinned commit, applies the patches and merges the
configuration, so it costs a full compile. While iterating on files that already exist in
`build/kernel/linux`:

```sh
./scripts/build-kernel.sh --incremental
```

This reuses the sources, `.config` and object files as they are and only runs `make`. Patches
and edits under `kernel/config/` are **not** re-applied — those need a clean build. An
interrupted build is continued the same way.

### Clean and start over

After editing `kernel/patches/` or `kernel/config/` the export, patch and config merge have
to run again, but the kernel sources do not have to be downloaded a second time:

```sh
./scripts/build-kernel.sh --rebuild   # remove the build directory, then build again
./scripts/build-kernel.sh --clean     # remove the build directory only (manual use)
./scripts/build-kernel.sh --clean-all # also remove the upstream clone; next build re-clones
```

`build/kernel` (exported sources, objects and artifacts) and `build/upstream-linux` are fixed
paths. Keeping the clone is worth it because re-cloning means downloading the shallow kernel
tree again. When either path is a symlink, `--clean` removes what it points at and the dangling
link as well.

## Build the initramfs

You can build the SD variant immediately. **Prepare the [root filesystem](rootfs.md) first for UFS.** The UFS initramfs identifies the ext4 filesystem on `userdata` by its UUID, not the GPT PARTUUID. Do not reformat it for a kernel update.

A **statically linked arm64 BusyBox** is needed either way. Debian's `busybox-static` package
provides one:

```sh
mkdir -p build
( cd build && apt download busybox-static:arm64 )
dpkg-deb -x build/busybox-static_*_arm64.deb build/busybox-arm64
cp build/busybox-arm64/usr/bin/busybox build/busybox-aarch64
```

`apt download` needs `sudo dpkg --add-architecture arm64 && sudo apt update` first; alternatively
download the same `.deb` from any Debian mirror and unpack it.

Then pick the init for the route:

```
initramfs
├── SD route   ./scripts/build-initramfs.sh -i init-sd         -> build/initrd-init-sd.gz
│              uses boot/init-sd: waits for the card, mounts root.img
└── UFS route  ./scripts/build-initramfs.sh -i init-ufs        -> build/initrd-init-ufs.gz
               uses boot/init-ufs: mounts internal UFS userdata by ext4 UUID
```

The two images differ only in that init; neither falls back to the other medium.

- paths are fixed (`build/busybox-aarch64`, `build/initrd-<init>.gz`); use a symlink to move them;
- an existing artifact is **not** replaced unless `-f` is given;
- two builds from the same inputs are byte-identical (timestamps are normalised);
- For UFS, `blkid` reads the UUID from `build/root.img`. This must be a raw ext4 filesystem, not a whole disk or an Android sparse image. If `GS865_ROOTFS_UUID` is set, it must match the image.
- Without the image, the builder uses `GS865_ROOTFS_UUID` first, then `build/rootfs.uuid`. It fails if neither is available. A successful UFS build saves the UUID in `build/rootfs.uuid` and includes `/rootfs.uuid` in the initramfs. Keep the cache with the matching root.
- If the root was installed directly on the board, run `sudo blkid -p -s UUID -o value /dev/disk/by-partlabel/userdata` there. On the build host, enter the UUID printed by that command and rebuild:

```sh
read -r root_uuid
GS865_ROOTFS_UUID="$root_uuid" ./scripts/build-initramfs.sh -i init-ufs -f
```

Use the new `build/initrd-init-ufs.gz` with the matching `Image` and `gs865.dtb` in the [UFS installation steps](ufs.md).

## Where the artifacts go

```
build/kernel/artifacts/
├── Image
├── gs865.dtb
└── modules/lib/modules/<kernel version>/
build/
├── initrd-init-sd.gz
└── initrd-init-ufs.gz
```

| Route | Boot partition gets | Root filesystem gets |
| --- | --- | --- |
| SD card | `Image`, `gs865.dtb`, `initrd-init-sd.gz` renamed to `initrd.gz` | `modules/lib/modules/<version>/` |
| Internal UFS | `Image`, `gs865.dtb`, `initrd-init-ufs.gz` renamed to `initrd.gz` | `modules/lib/modules/<version>/` |

`Image` and its modules must come from the same build: if the versions disagree, the drivers
shipped as modules (display, audio, network) go missing after boot.

## Common problems

- **The build directory already exists**: the script stops with an error. Remove the old directory or use a new name.
- **The configuration check fails**: an option no longer exists in this kernel version or is limited by a dependency. Fix the fragments under `kernel/config/` for the key named in the error; do not remove the check.
- **The device tree did not change**: `gs865.dtb` is generated from `board/gs865.dtsi`, so rebuild after editing the `.dtsi`; there is no separate `make dtbs` step.
- **Building under `/mnt`**: much slower, and case, line-ending or permission problems can break it. Move to the Linux filesystem.
