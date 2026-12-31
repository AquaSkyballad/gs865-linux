# GS865 Linux installation guide

[简体中文](../zh/getting-started.md)

Back up the device, prepare OpenABL, then compile the Linux kernel and build the Debian 13 image on a computer. **Both UFS and SD boot require a computer and OpenABL.** After section 3, follow just one installation route.

## 1. Prepare and back up the device

### 1.1 Identify the board and export your data

Power off and check the PCB for **`AJX_V1.2_20220312`**. Devices sold as GS865, GT865L or CTF865 come in different configurations. Use the board number to identify yours.

While the original system still boots, export personal files and app data to the computer. Record the model, firmware version and active slot. Copy any files you want to keep from the SD card too.

> [!IMPORTANT]
> Installing OpenABL for the first time changes an internal bootloader partition even for SD boot. Some Fanconn firmware sets hardware fuses that restrict replacement. An unlocked bootloader alone does not establish ABL write access. Keep the original bootloader if the board number differs or write access is unclear.

### 1.2 Prepare a computer and tools

- **Computer:** Use Debian or Ubuntu with administrator access and an internet connection. This computer is the *host*. Allow about 10 GB for kernel sources and build output, plus space for the factory ROM, backups and system images.
- **Power and accessories:** Prepare a 12 V DC supply rated for at least 1 A with a 5.5 × 2.5 mm barrel plug and a USB-A to USB-C data cable. Bring a USB keyboard if you plan to log in to Debian with an HDMI display.
- **Installation medium:** UFS installation uses fastboot and needs no SD card. To keep Android, also prepare a microSD card and a reader.

Run the following on the host. Install the USB, backup and bootloader tools:

```sh
sudo apt update
sudo apt install git python3 usbutils adb fastboot
sudo apt install qdl
```

> [!NOTE]
> Use a `qdl` build with XML `<read>` support. If your distribution does not package it, see the [qdl installation instructions](https://github.com/linux-msm/qdl). QFIL can connect to 9008 on Windows. On Windows with WSL, attach the USB device to WSL first, for example with `usbipd-win`. The full WSL workflow is unverified. The commands below use a Linux host with direct USB access and loop mounts.

The backup tool is part of the repository. If you already have a `gs865-linux` checkout matching this guide, enter its root directory. For a new checkout, run:

```sh
cd "$HOME" &&
    git clone https://github.com/AquaSkyballad/gs865-linux.git &&
    cd gs865-linux
```

Use the same branch or tag as this guide. Check that `scripts/backup-ufs.py` is present and run the rest of section 1 from this directory.

### 1.3 Get the factory ROM and Firehose programmer

Open the [AidLux GS865 manual](https://legacy.docs.aidlux.com/guide/hardware/ai-box/AidBox-GS865-manual), follow the [image download link](https://file.aidlux.com/files?folder_id=70a0ea9e) and download the full factory ROM ZIP for your device. Extract it and find `prog_firehose_ddr.elf`, the **Firehose programmer** used by the EDL tool.

Note the full path to `prog_firehose_ddr.elf` for section 1.5. Keep the factory ZIP. The script generates read-only lists, so leave the ROM’s `rawprogram*.xml` and `patch*.xml` out of the backup procedure.

### 1.4 Enter EDL mode

1. Shut down and unplug power from the GS865. Connect only this board to the host using its USB-C debug port.
2. Hold the BOOT switch in the small hole below and to the left of the rear power socket. Apply power and release the switch when the computer detects the board.
3. Run `lsusb -d 05c6:9008` on the host. Look for exactly one `05c6:9008` device. Qualcomm EDL is distinct from the fastboot mode used later.

### 1.5 Back up the factory partitions

Read the primary and backup GPTs from all six UFS logical units (LUNs 0–5), then back up **every partition except `userdata` and `super`**. This preserves both bootloader slots, firmware, boot settings and device calibration data so you can recover individual partitions.

For example, a 97-partition layout produces 12 GPT files and 95 partition images totalling about 2.17 GiB. Allow at least 3 GiB of free space on the host. The commands below calculate the actual image count and size from the device’s GPTs.

Replace the example `--loader` path with the path to the extracted programmer. Use `--output` to name a new directory outside the repository. The script creates it. If the directory already exists, choose another name to keep the original backup intact.

```sh
./scripts/backup-ufs.py backup \
    --loader "$HOME/gs865-rom/prog_firehose_ddr.elf" \
    --output "$HOME/gs865-backup"
```

1. The script reads and checks the partition tables. After the read, `qdl` resets the board. The terminal shows `GPT OK`, the partition count and the space required.
2. Leave the script running. After the reset, repeat section 1.4 with **the same board on the same USB port**. Check `lsusb -d 05c6:9008` in another terminal, then press Enter in the original terminal.
3. The script reads the partitions, checks image sizes and generates `SHA256SUMS`. Wait for `Backup complete` before disconnecting the board.

### 1.6 Check and store the backup

Verify the GPTs, image list, file sizes and SHA256 checksums offline on the host. Use the same directory as `--output` in section 1.5.

```sh
./scripts/backup-ufs.py verify "$HOME/gs865-backup"
```

After `Verified` appears, copy the whole directory to another drive. Verify the copy with `./scripts/backup-ufs.py verify "/path/to/backup"`, substituting its actual path. For 95 partitions and 12 GPT files, expect `Verified 107 files`.

If a read is interrupted or verification fails, save the error output, resolve the problem and repeat the backup in a new directory. Verify it before flashing.

> [!NOTE]
> See the [partition table](reference/boot/partitions.md) for the full list and layout.

> [!IMPORTANT]
> Keep this backup private for EDL recovery of this device. It contains irreplaceable data such as device addresses and calibration files. It excludes `userdata` and `super`. Keep the matching factory ROM and check that you can open the personal files exported in section 1.1.

## 2. Check or install OpenABL

### 2.1 Identify the current bootloader

After leaving EDL, keep only the target GS865 connected. If the device is already in fastboot, go straight to the device query. Otherwise, enter fastboot from the running system:

- **Debian:** Run `sudo systemctl reboot --reboot-argument=bootloader` on the board.
- **Factory Android:** Enable USB debugging, authorise the host and run `adb reboot bootloader` on the host.

[The OpenABL 1.2 boot menu does not respond to a USB keyboard](reference/boot/README.md), so holding Delete will not enter fastboot.

List devices on the host:

```sh
fastboot devices
```

Check that only the target device is listed. Run the next line, type its full serial from the first column and press Enter. Keep using this terminal.

```sh
read -r serial
```

Query the bootloader. In the commands below, `$serial` expands to the serial number you just entered:

```sh
fastboot -s "$serial" getvar product
fastboot -s "$serial" getvar version-bootloader
fastboot -s "$serial" getvar current-slot
fastboot -s "$serial" getvar unlocked
```

Record the active slot and use the output to decide what to do next:

- **OpenABL already installed:** If `product: OpenABL` is shown and the version suits your route, continue at section 3. The UFS image installer requires unlocked OpenABL 1.2 with two slots and `a` active.
- **Factory bootloader:** The example below requires an unlocked device with slot `a` active and permission to flash `abl_a` over fastboot.

> [!WARNING]
> Stop here if you cannot identify the active slot, the bootloader restricts writes or the device requires EDL installation. Section 1 covers EDL reads only. Keep the slot and GPT intact. See [fastboot troubleshooting](troubleshooting/README.md#fastboot).

### 2.2 Build OpenABL

Prepare Docker on the host with support for amd64 containers. Start in your home directory. These commands download OpenABL v1.2 into its own checkout and build the `sm8250` image for the GS865:

```sh
cd "$HOME" &&
    git clone --branch v1.2 --depth 1 https://github.com/OpenHandheldCollective/OpenABL.git &&
    cd OpenABL &&
    ./build.sh sm8250 &&
    sha256sum build/out/abl_signed-SM8250.elf
```

Compare the digest with `build/out/abl_signed-SM8250.elf.sha256`. Continue only if they match.

### 2.3 Write ABL to the active slot

From the `OpenABL` directory, recheck the device, active slot and target size:

```sh
fastboot devices
fastboot -s "$serial" getvar current-slot
fastboot -s "$serial" getvar partition-size:abl_a
```

> [!CAUTION]
> This replaces `abl_a`. Confirm the serial from section 2.1, active slot `a`, a 1 MiB `abl_a` and a verified backup. Keep power and USB connected. Leave `abl_b`, `xbl` and `xbl_config` intact.

```sh
fastboot -s "$serial" flash abl_a build/out/abl_signed-SM8250.elf
```

Wait for `OKAY` on both `Sending` and `Writing`, followed by `Finished`. On failure, save the output. Stay in fastboot if it is still available and follow [bootloader recovery](installation/recovery.md) even if the device no longer appears in fastboot.

### 2.4 Verify the bootloader

```sh
fastboot -s "$serial" reboot bootloader
```

After the device reconnects, repeat the queries in section 2.1. Look for `product: OpenABL` and `version-bootloader: 1.2`.

## 3. Build Linux from source

### 3.1 Set up the build host

This build stage only needs the host. Keep the checkout and build directory on a Linux filesystem, for example under `~/`. Install the build tools:

```sh
sudo apt update
sudo apt install git make gcc g++ libncurses-dev bc bison flex libssl-dev libelf-dev \
    device-tree-compiler python3 kmod cpio gzip file util-linux e2fsprogs gcc-aarch64-linux-gnu
```

### 3.2 Return to the source directory

Return to the `gs865-linux` checkout from section 1.2. If you used another location, substitute its path below.

```sh
cd "$HOME/gs865-linux"
```

Check for `scripts/`, `boot/` and `rootfs/`. Run the remaining build commands from this directory.

### 3.3 Build the kernel, device tree and modules

The first run downloads the kernel source to `build/upstream-linux`. The build directory `build/kernel` must not exist yet. Set `JOBS` to limit parallelism. For example, prefix the command with `JOBS=8` to run up to eight jobs at once.

```sh
./scripts/build-kernel.sh
```

Depending on the host, the build can take ten minutes to several tens of minutes. When `Artifacts:` appears, check `build/kernel/artifacts/` for `Image`, `gs865.dtb` and `modules/`. Keep all three from the same build.

### 3.4 Prepare BusyBox

Both routes need a **statically linked arm64 BusyBox**. Prepare it on the host now. The next page builds the startup image for your chosen route. If `build/busybox-aarch64` is already in place, go straight to the next step.

```sh
mkdir -p build
sudo dpkg --add-architecture arm64 && sudo apt update
cd build && apt download busybox-static:arm64
cd ..
dpkg-deb -x build/busybox-static_*_arm64.deb build/busybox-arm64
cp build/busybox-arm64/usr/bin/busybox build/busybox-aarch64
```

<details>
<summary>When APT does not offer arm64 packages</summary>

If the host APT mirrors do not carry arm64 packages, download the arm64 `.deb` from [Debian’s busybox-static page](https://packages.debian.org/trixie/arm64/busybox-static/download) into `build/` and run the extraction and copy commands above. Keep just one matching `.deb` in `build/`. If the package uses `bin/busybox`, copy from that path to the same destination.

</details>

### 3.5 Choose an installation route

Once `build/busybox-aarch64` is ready, follow one route only. Both lead to section 5, First boot.

| Section 4 | When to use it | What changes |
| --- | --- | --- |
| [Install to UFS with fastboot](installation/ufs.md) | Everyday use from internal storage; no SD card needed | Erases Android boot and recovery on both slots and overwrites `userdata` and `vm-system_a` |
| [Prepare a bootable SD card](installation/sd.md) | Keep Android, try Debian or make a rescue card | Formats the card and stores both Debian and the boot files on it |

> [!NOTE]
> Already booted Debian from SD? [Install directly on the board](installation/ufs-from-sd.md) instead of using fastboot. This also erases Android boot and recovery on both slots and replaces the internal system and user data.
