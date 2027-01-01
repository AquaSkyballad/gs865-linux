# Partition table

[中文](../../../zh/reference/boot/partitions.md)

The UFS holds 6 LUNs with 97 partitions. Type GUIDs, names, start positions and
factory attributes come from the vendor firmware and follow the GPT slot order.

> [!CAUTION]
> **Experimental**: the table and the rebuild tool have only been checked against
> 128 GB units. They are not validated on other machines, other capacities or a
> damaged partition table. Writing a partition table is high risk: back up first
> and make sure an EDL recovery path is available.

Machine-readable form: [`board/gpt/gs865-partitions.json`](../../../../board/gpt/gs865-partitions.json).
Rebuild and check tool: [`scripts/make-gpt.py`](../../../../scripts/make-gpt.py).

## Rules

- **4096-byte logical sectors.** The GPT header sits at LBA1 and the entry array
  occupies LBA2..5 (16 KiB), so `first_usable = 6`.
- Only `userdata`, `xbl_config_a` and `xbl_config_b` grow: they fill the rest of
  their LUN, so their end position depends on the UFS capacity. Every other
  range is fixed.
- LUN 3, 4 and 5 keep unallocated space at the end; that is part of the factory
  layout.
- The **type GUID column is a partition type identifier**, identical on every
  unit of this model. It is not a per-unit ID and can be copied as is.
- **Partition unique GUIDs are not part of the layout**: different firmware
  builds produce different values, even between two packages for the same
  model. The tool derives them from `disk GUID + LUN + label`, so rebuilding the
  same disk twice gives the same bytes.
- **The disk GUID is unique per unit** and must be supplied when rebuilding.
- **A/B slot attributes are runtime state**: the bootloader rewrites the
  priority / tries / successful bits (48..63) on every boot. The table lists the
  factory values.

## Warnings

- The contents of `persist`, `devinfo`, `modemst1/2`, `fsg`, `fsc`, `keystore`,
  `cdt` and `frp` are bound to the device. Rebuilding the table restores their
  positions only, not their contents.
- A wrong partition table leaves the unit unbootable and EDL is the only
  recovery path. **The tool never writes a block device**: `build` only emits the
  main and backup images; flashing them is a separate step with fastboot, EDL or
  `dd`.
- Capacities differ (128 GB / 256 GB). Use the generator with the real sector
  count instead of copying a fixed image.

## Usage

```sh
# read-only check of one LUN against the table
python3 scripts/make-gpt.py check --lun 4 --device /dev/sde

# build for the real sector count (disk GUID required, unique per unit)
python3 scripts/make-gpt.py build --lun 4 --sectors 524288 \
    --disk-guid 91a83f8e371416d1e252987309d0883e --out gpt4.bin

# verify a previously built image
python3 scripts/make-gpt.py verify --lun 4 --sectors 524288 \
    --disk-guid 91a83f8e371416d1e252987309d0883e --file gpt4.bin
```

For `--sectors`, divide the LUN size in bytes (`blockdev --getsize64 /dev/sdX`) by 4096. Do not use the raw output of `blockdev --getsz /dev/sdX`: it counts 512-byte units.

## Android partitions affected by UFS installation

Recovery has its own kernel. To prevent Android or Recovery from formatting the Debian root partition (`userdata`), the fastboot installer first erases `boot_a`, `boot_b`, `recovery_a` and `recovery_b`. Preparing an SD card alone does not do this.

`super` (6 GiB) holds Android dynamic partitions. UFS installation preserves it and does not configure swap there. If you repurpose it for swap or storage, restoring Android requires a matching `super` image. The partition backup tool excludes `super` and `userdata`.

## LUN summary

| LUN | Partitions | GPT entries | Use |
| --- | --- | --- | --- |
| 0 | 20 | 32 | system data: `ssd`, `persist`, `misc`, `devinfo`, `frp`, `userdata` |
| 1 | 2 | 32 | `xbl` and `xbl_config`, slot a |
| 2 | 2 | 32 | `xbl` and `xbl_config`, slot b |
| 3 | 4 | 32 | platform data: `cdt`, `ddr`, `mdmddr` |
| 4 | 60 | 64 | boot and firmware, slot a: `abl`, `boot`, `dtbo`, `hyp`, `tz`, `modem` |
| 5 | 9 | 32 | boot and firmware, slot b |
## Partition details

| LUN | # | Label | Type GUID | First LBA | Last LBA | Factory attributes |
| --- | --- | --- | --- | --- | --- | --- |
| 0 | 0 | `ssd` | `2c86e742-745e-4fdd-bfd8-b6a7ac638772` | 6 | 7 | `0x0000000000000000` |
| 0 | 1 | `nvdata1` | `97745aba-135a-44c3-9adc-05616173c25c` | 8 | 263 | `0x0000000000000000` |
| 0 | 2 | `nvdata2` | `97745aba-135a-44c3-9adc-05616173c26a` | 264 | 519 | `0x0000000000000000` |
| 0 | 3 | `persist` | `6c95e238-e343-4ba8-b489-8681ed22ad0b` | 520 | 8711 | `0x0000000000000000` |
| 0 | 4 | `misc` | `82acc91f-357c-4a68-9c8f-689e1b1a23a1` | 8712 | 8967 | `0x0000000000000000` |
| 0 | 5 | `keystore` | `de7d4029-0f5b-41c8-ae7e-f6c023a02b33` | 8968 | 9095 | `0x0000000000000000` |
| 0 | 6 | `frp` | `91b72d4d-71e0-4cbf-9b8e-236381cff17a` | 9096 | 9223 | `0x0000000000000000` |
| 0 | 7 | `super` | `89a12de1-5e41-4cb3-8b4c-b1441eb5da38` | 9224 | 1582087 | `0x0000000000000000` |
| 0 | 8 | `recovery_a` | `d504d6db-fa92-4853-b59e-c7f292e2ea19` | 1582088 | 1607687 | `0x0000000000000000` |
| 0 | 9 | `recovery_b` | `352b8083-9c0c-4bed-9917-cb5eabd64d41` | 1607688 | 1633287 | `0x0000000000000000` |
| 0 | 10 | `vbmeta_system_a` | `1344859d-3a6a-4c14-a316-9e696b3a5400` | 1633288 | 1633303 | `0x1000000000000000` |
| 0 | 11 | `vbmeta_system_b` | `fe3ab853-5b66-4d4a-bf85-8d90af1c2c4a` | 1633304 | 1633319 | `0x1000000000000000` |
| 0 | 12 | `metadata` | `988a98c9-2910-4123-aaec-1cf6b1bc28f9` | 1633320 | 1637415 | `0x0000000000000000` |
| 0 | 13 | `vm-system_a` | `c5f681cc-9742-4641-be4e-976eeb638eee` | 1637416 | 1670183 | `0x0000000000000000` |
| 0 | 14 | `vm-system_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 1670184 | 1702951 | `0x0000000000000000` |
| 0 | 15 | `rawdump` | `66c9b323-f7fc-48b6-bf96-6f32e335a428` | 1702952 | 1735719 | `0x0000000000000000` |
| 0 | 16 | `qpdata1` | `97745aba-135a-44c3-9adc-05616173c27b` | 1735720 | 1752103 | `0x0000000000000000` |
| 0 | 17 | `qpdata2` | `97745aba-135a-44c3-9adc-05616173c28d` | 1752104 | 1754663 | `0x0000000000000000` |
| 0 | 18 | `splash` | `97745aba-135a-44c3-9adc-05616173c28d` | 1754664 | 1762855 | `0x0000000000000000` |
| 0 | 19 | `userdata` | `1b81e7e6-f50d-419b-a739-2aeef8da3335` | 1762856 | 30693370 + | `0x0000000000000000` |
| 1 | 0 | `xbl_a` | `dea0ba2c-cbdd-4805-b4f9-f428251c3e98` | 6 | 901 | `0x1000000000000000` |
| 1 | 1 | `xbl_config_a` | `5a325ae4-4276-b66d-0add-3494df27706a` | 902 | 2042 + | `0x0000000000000000` |
| 2 | 0 | `xbl_b` | `dea0ba2c-cbdd-4805-b4f9-f428251c3e98` | 6 | 901 | `0x1000000000000000` |
| 2 | 1 | `xbl_config_b` | `5a325ae4-4276-b66d-0add-3494df27706a` | 902 | 2042 + | `0x0000000000000000` |
| 3 | 0 | `ALIGN_TO_128K_1` | `fde1604b-d68b-4bd4-973d-962ae7a1ed88` | 6 | 31 | `0x1000000000000000` |
| 3 | 1 | `cdt` | `a19f205f-ccd8-4b6d-8f1e-2d9bc24cffb1` | 32 | 63 | `0x1000000000000000` |
| 3 | 2 | `ddr` | `20a0c19c-286a-42fa-9ce7-f64c3226a794` | 64 | 575 | `0x1000000000000000` |
| 3 | 3 | `mdmddr` | `433ee193-1a8e-4d35-860f-ff66676af52b` | 576 | 831 | `0x0000000000000000` |
| 4 | 0 | `aop_a` | `d69e90a5-4cab-0071-f6df-ab977f141a7f` | 6 | 133 | `0x1000000000000000` |
| 4 | 1 | `tz_a` | `a053aa7f-40b8-4b1c-ba08-2f68ac71a4f4` | 134 | 1157 | `0x1000000000000000` |
| 4 | 2 | `hyp_a` | `e1a6a689-0c8d-4cc6-b4e8-55a4320fbd8a` | 1158 | 3205 | `0x0000000000000000` |
| 4 | 3 | `modem_a` | `ebd0a0a2-b9e5-4433-87c0-68b6b72699c7` | 3206 | 104325 | `0x1000000000000000` |
| 4 | 4 | `bluetooth_a` | `6cb747f1-c2ef-4092-add0-ca39f79c7af4` | 104326 | 104581 | `0x1000000000000000` |
| 4 | 5 | `mdtpsecapp_a` | `ea02d680-8712-4552-a3be-e6087829c1e6` | 104582 | 105605 | `0x1000000000000000` |
| 4 | 6 | `mdtp_a` | `3878408a-e263-4b67-b878-6340b35b11e3` | 105606 | 113797 | `0x1000000000000000` |
| 4 | 7 | `abl_a` | `bd6928a1-4ce0-a038-4f3a-1495e3eddffb` | 113798 | 114053 | `0x1000000000000000` |
| 4 | 8 | `dsp_a` | `7efe5010-2a1a-4a1a-b8bc-990257813512` | 114054 | 130437 | `0x1000000000000000` |
| 4 | 9 | `keymaster_a` | `a11d2a7c-d82a-4c2f-8a01-1805240e6626` | 130438 | 130565 | `0x1000000000000000` |
| 4 | 10 | `boot_a` | `20117f86-e985-4357-b9ee-374bc1d8487d` | 130566 | 155141 | `0x0000000000000000` |
| 4 | 11 | `cmnlib_a` | `73471795-ab54-43f9-a847-4f72ea5cbef5` | 155142 | 155269 | `0x1000000000000000` |
| 4 | 12 | `cmnlib64_a` | `8ea64893-1267-4a1b-947c-7c362acaad2c` | 155270 | 155397 | `0x1000000000000000` |
| 4 | 13 | `devcfg_a` | `f65d4b16-343d-4e25-aafc-be99b6556a6d` | 155398 | 155429 | `0x0000000000000000` |
| 4 | 14 | `qupfw_a` | `21d1219f-2ed1-4ab4-930a-41a16ae75f7f` | 155430 | 155449 | `0x0000000000000000` |
| 4 | 15 | `vbmeta_a` | `4b7a15d6-322c-42ac-8110-88b7da0c5d77` | 155450 | 155465 | `0x1000000000000000` |
| 4 | 16 | `dtbo_a` | `24d0d418-d31d-4d8d-ac2c-4d4305188450` | 155466 | 161609 | `0x0000000000000000` |
| 4 | 17 | `uefisecapp_a` | `be8a7e08-1b7a-4cae-993a-d5b7fb55b3c2` | 161610 | 162121 | `0x0000000000000000` |
| 4 | 18 | `multiimgoem_a` | `e126a436-757e-42d0-8d19-0f362f7a62b8` | 162122 | 162129 | `0x1000000000000000` |
| 4 | 19 | `multiimgqti_a` | `846c6f05-eb46-4c0a-a1a3-3648ef3f9d0e` | 162130 | 162137 | `0x1000000000000000` |
| 4 | 20 | `vm-linux_a` | `cb67e78c-d427-451b-8fef-9449fb3ccf27` | 162138 | 170329 | `0x0000000000000000` |
| 4 | 21 | `featenabler_a` | `741813d2-8c87-4465-8c69-032c771ccce7` | 170330 | 170361 | `0x0000000000000000` |
| 4 | 22 | `imagefv_a` | `17911177-c9e6-4372-933c-804b678e666f` | 170362 | 170873 | `0x0000000000000001` |
| 4 | 23 | `aop_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 170874 | 171001 | `0x0000000000000000` |
| 4 | 24 | `tz_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 171002 | 172025 | `0x0000000000000000` |
| 4 | 25 | `hyp_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 172026 | 174073 | `0x0000000000000000` |
| 4 | 26 | `modem_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 174074 | 275193 | `0x1000000000000000` |
| 4 | 27 | `bluetooth_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 275194 | 275449 | `0x1000000000000000` |
| 4 | 28 | `mdtpsecapp_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 275450 | 276473 | `0x1000000000000000` |
| 4 | 29 | `mdtp_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 276474 | 284665 | `0x1000000000000000` |
| 4 | 30 | `abl_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 284666 | 284921 | `0x1000000000000000` |
| 4 | 31 | `dsp_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 284922 | 301305 | `0x1000000000000000` |
| 4 | 32 | `keymaster_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 301306 | 301433 | `0x1000000000000000` |
| 4 | 33 | `boot_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 301434 | 326009 | `0x0000000000000000` |
| 4 | 34 | `cmnlib_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 326010 | 326137 | `0x1000000000000000` |
| 4 | 35 | `cmnlib64_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 326138 | 326265 | `0x1000000000000000` |
| 4 | 36 | `devcfg_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 326266 | 326297 | `0x0000000000000000` |
| 4 | 37 | `qupfw_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 326298 | 326317 | `0x0000000000000000` |
| 4 | 38 | `vbmeta_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 326318 | 326333 | `0x1000000000000000` |
| 4 | 39 | `dtbo_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 326334 | 332477 | `0x0000000000000000` |
| 4 | 40 | `uefisecapp_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 332478 | 332989 | `0x0000000000000000` |
| 4 | 41 | `multiimgoem_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 332990 | 332997 | `0x1000000000000000` |
| 4 | 42 | `multiimgqti_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 332998 | 333005 | `0x1000000000000000` |
| 4 | 43 | `vm-linux_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 333006 | 341197 | `0x0000000000000000` |
| 4 | 44 | `featenabler_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 341198 | 341229 | `0x0000000000000000` |
| 4 | 45 | `imagefv_b` | `77036cd4-03d5-42bb-8ed1-37e5a88baa34` | 341230 | 341741 | `0x0000000000000001` |
| 4 | 46 | `devinfo` | `65addcf4-0c5c-4d9a-ac2d-d90b5cbfcd03` | 341742 | 341742 | `0x1000000000000000` |
| 4 | 47 | `dip` | `4114b077-005d-4e12-ac8c-b493bda684fb` | 341743 | 341998 | `0x1000000000000000` |
| 4 | 48 | `apdp` | `e6e98da2-e22a-4d12-ab33-169e7deaa507` | 341999 | 342062 | `0x0000000000000000` |
| 4 | 49 | `msadp` | `ed9e8101-05fa-46b7-82aa-8d58770d200b` | 342063 | 342126 | `0x0000000000000000` |
| 4 | 50 | `spunvm` | `e42e2b4c-33b0-429b-b1ef-d341c547022c` | 342127 | 350318 | `0x0000000000000000` |
| 4 | 51 | `limits` | `10a0c19c-516a-5444-5ce3-664c3226a794` | 350319 | 350319 | `0x1000000000000000` |
| 4 | 52 | `limits-cdsp` | `545d3707-8329-40e8-8b5e-3e554cbdc786` | 350320 | 350320 | `0x1000000000000000` |
| 4 | 53 | `logfs` | `bc0330eb-3410-4951-a617-03898dbe3372` | 350321 | 352368 | `0x0000000000000000` |
| 4 | 54 | `logdump` | `5af80809-aabb-4943-9168-cdfc38742598` | 352369 | 368752 | `0x0000000000000000` |
| 4 | 55 | `storsec` | `02db45fe-ad1b-4cb6-aecc-0042c637defa` | 368753 | 368784 | `0x1000000000000000` |
| 4 | 56 | `uefivarstore` | `165bd6bc-9250-4ac8-95a7-a93f4a440066` | 368785 | 368912 | `0x1000000000000000` |
| 4 | 57 | `secdata` | `76cfc7ef-039d-4e2c-b81e-4dd8c2cb2a93` | 368913 | 368919 | `0x1000000000000000` |
| 4 | 58 | `vm-keystore` | `665fe2a8-2f28-44b7-b12d-e89eec9ee9f7` | 368920 | 368951 | `0x0000000000000000` |
| 4 | 59 | `vm-data` | `c9bb2aa8-af8f-49b3-b723-a890a2c8e6d3` | 368952 | 369975 | `0x0000000000000000` |
| 5 | 0 | `ALIGN_TO_128K_2` | `6891a3b7-0ccc-4705-bb53-2673cac193bd` | 6 | 31 | `0x1000000000000000` |
| 5 | 1 | `modemst1` | `ebbeadaf-22c9-e33b-8f5d-0e81686a68cb` | 32 | 543 | `0x0000000000000000` |
| 5 | 2 | `modemst2` | `0a288b1f-22c9-e33b-8f5d-0e81686a68cb` | 544 | 1055 | `0x0000000000000000` |
| 5 | 3 | `fsg` | `638ff8e2-22c9-e33b-8f5d-0e81686a68cb` | 1056 | 1567 | `0x1000000000000000` |
| 5 | 4 | `fsc` | `57b90a16-22c9-e33b-8f5d-0e81686a68cb` | 1568 | 1599 | `0x0000000000000000` |
| 5 | 5 | `mdm1m9kefs3` | `bf64fb9c-22c9-e33b-8f5d-0e81686a68cb` | 1600 | 2111 | `0x1000000000000000` |
| 5 | 6 | `mdm1m9kefs1` | `2290be64-22c9-e33b-8f5d-0e81686a68cb` | 2112 | 2623 | `0x0000000000000000` |
| 5 | 7 | `mdm1m9kefs2` | `346c26d1-22c9-e33b-8f5d-0e81686a68cb` | 2624 | 3135 | `0x0000000000000000` |
| 5 | 8 | `mdm1m9kefsc` | `5cb43a64-22c9-e33b-8f5d-0e81686a68cb` | 3136 | 3136 | `0x0000000000000000` |
