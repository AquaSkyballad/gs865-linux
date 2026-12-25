# Display and HDMI

[中文](../../../zh/reference/hardware/display.md)

## Path

```
SoC (MDSS/DPU) ── DSI0 (4 lanes) ──┐
                                  ├── bridge chip ── HDMI port ── display
                  DSI1 (4 lanes) ──┘
```

| Stage | Notes |
| --- | --- |
| DSI controllers | Two: `0xae94000` (DSI0) and `0xae96000` (DSI1), each with a 7 nm DSI PHY (`0xae94400` / `0xae96400`) |
| Per link | 4 data lanes, RGB888 (24 bpp) |
| Bridge chip | DSI → HDMI. Board marking **F7589X**, **QFN-64** package; no public datasheet exists for this marking, so it is **suspected to be a custom part**. The vendor device tree maps it to an `lt,lt9611uxc` node (`i2c@984000`, address `0x2b`), but the part is not a Lontium device and vendor Android never instantiated that driver either |
| HDMI port | One, vendor rates it HDMI 2.0 / 4K60 |
| Bridge supply | Two enables: **GPIO 61 = 3.3 V**, **GPIO 11 = 1.2 V**, feeding the HDMI bridge |

The vendor manual's specification table also lists a "DP 1.2 output, 4K@60", but there is no separate DP connector on the panel. The current guess is that DP can come out over USB-C; this has not been verified.

## EDID and display identification

The bridge chip does **not** read the monitor's EDID/DDC, and HPD does not take part in mode negotiation: output timing is fixed by the host side. Whatever display is attached receives exactly what the host sends, and can only report "no signal" or "format not supported" if it cannot lock.

## Vendor Android default output

Data measured on the running vendor Android:

| Item | Value |
| --- | --- |
| Whole-screen mode | 3840 × 2160 @ 60.000004 Hz, whole-screen pixel clock 669.6 MHz |
| Topology | Dual DSI bonded: DSI0 + DSI1 both active, both PHYs enabled, DSI0's PLL driving both link clocks |
| Per-link timing | 1920 × 2160, H front/sync/back 176 / 88 / 296 (h total 2480), V front/sync/back 8 / 10 / 72 (v total 2250), 334.8 MHz per link |
| Traffic | `burst_mode`, 24 bpp, no DSC |
| Bridge chip | No I2C driver loaded; the chip runs on its own defaults |

So the two DSI links split the frame left/right: DSI0 carries the left 1920 pixels, DSI1 the right 1920, and the bridge composes a 3840-wide frame.

## Timing budget

The DSI PHY exposes three operating points:

| Operating point (byte clock) | Covers pixel clock (4 lanes, RGB888) |
| --- | --- |
| 187.5 MHz | ≤ 250 MHz |
| 300 MHz | ≤ 400 MHz |
| 358 MHz | ≤ 477.33 MHz (top step) |

The relation is `byte clock = pixel clock × 0.75` (24 bpp / 8 bit / 4 lanes). Beyond 358 MHz there is no higher step, so a single 4-lane link tops out at roughly **pixel clock 477 MHz**. Higher whole-screen bandwidth needs either both DSI links carrying half each, or DSC compression — the vendor 4K60 default uses the former.
