# Power and PMIC

[中文](../../../zh/reference/hardware/power.md)

## Input and switches

| Item | Value |
| --- | --- |
| Input | 12 V DC (5.5 × 2.5 mm barrel jack, "5525") |
| Rated current | Vendor datasheet says 12 V / 5.5 A, the quick-start page says a 12 V / 3 A adapter; the two disagree |
| Power draw | Vendor states 10 W |
| Panel | One power switch, one single-colour status LED |
| RTC battery | A coin-cell holder is present; an ML621 or compatible rechargeable cell may be fitted when needed. **Never fit a primary (non-rechargeable) cell** |

There is also an RGB LED on the main board. What drives it is not known yet; it lights blue when the box is powered on.

## PMIC set

PMICs enumerated on the live SPMI bus (device tree and runtime agree):

| PMIC | SPMI address | Role |
| --- | --- | --- |
| PM8150 | `0`, `1` | Primary: CPU/GPU rails, RTC (`rtc@6000` under `pmic@0`), ADC, GPIOs |
| PM8150B | `2`, `3` | Charging, Type-C/PD (`typec@1500`), VBUS (`usb-vbus-regulator@1100`), fuel gauge |
| PM8150L | `4`, `5` | Analog and LDO rails (camera, display) |

Present only in the vendor device tree, not enumerated on the board:

| PMIC | SPMI address | Notes |
| --- | --- | --- |
| PM8009 | `a`, `b` | Auxiliary LDO/SMPS; the vendor DT declares two parts, nothing answers on the board's SPMI bus |
| pmxprairie | `8`, `9` | Two more parts in the vendor DT; role unknown |

*Note: a node in the device tree does not mean the function exists on the board.*

## Board-level power control

| Function | Control |
| --- | --- |
| HDMI bridge supply | GPIO 61 enables 3.3 V, GPIO 11 enables 1.2 V (board DTS `gpio-hog`) |
| PCIe RC2 (RTL8111H) | GPIO 7, 89, 111 high; CLKREQ# on GPIO 86 (`pci_e2`) |
| PCIe RC1 | GPIO 48 high |
| USB-A 5 V | GPIO 117 enables the boost (node `usb2_ext_5v_boost` in the vendor device tree) |
| Speaker amplifiers | Not populated on this board; GPIO 26 / GPIO 127 are amplifier shutdown lines inherited from the development board, with no matching parts fitted |
| Codec reset | GPIO 32 (active-low) |
| Primary MI2S MCLK | GPIO 136 |

## RTC

The PM8150 RTC (`rtc0`) needs a working backup cell to keep counting without main power. The GS865 uses it as a counter, not as a source of absolute UTC. SPMI restricts setting the RTC.

After `systemd-timesyncd` synchronizes, `gs865-rtc-save.timer` periodically saves UTC and the available counter. On boot, `gs865-rtc-restore.service` advances system time by the elapsed count. If the counter is missing, moves backwards or jumps by more than 366 days, only the saved UTC is used as a lower bound. Without a saved time, startup proceeds normally. Network synchronization is needed for accurate time after a reset.
