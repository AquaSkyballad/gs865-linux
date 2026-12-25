# USB

[中文](../../../zh/reference/hardware/usb.md)

## Controllers and topology

| Port | Controller | Notes |
| --- | --- | --- |
| USB Type-C (debug/OTG) | dwc3 @ `0xa60000` | Device mode by default: connects to a host for ADB, flashing, USB gadget serial |
| USB 3.0 Type-A × 3 | dwc3 @ `0xa80000` → **GL3523** hub | 5 Gbps, arranged as 2 + 1 on the panel |

| Supporting part | Notes |
| --- | --- |
| GL3523 | USB 3.0 hub controller, fans one upstream port out to three A ports |
| FSA4480 | Type-C analog audio switch (vendor device tree places it on `i2c@884000`, address `0x43`) for USB-C headset / analog audio routing; **not confirmed as fitted on this unit** (this box has separate 3.5 mm jacks, so it may be unused) |
| PM8150B TCPM | Type-C CC detection and PD role negotiation |
| USB3 PHY | QMP PHY, two instances serving the two dwc3 controllers |
| A-port 5 V | GPIO 117 enables the boost converter (vendor device-tree node `usb2_ext_5v_boost`) |

## Type-C port

- Primarily a **debug** port: as a USB device it provides ADB, flashing, and a USB gadget serial console (`ttyGS0`).
- The vendor warns that some C-to-C cables may not be recognised; an A-to-C cable is recommended.
- Whether the port can source or sink power, and which PD profiles it supports, is not covered by vendor material.

## USB-A ports

- Three USB 3.0 (5 Gbps) A ports behind the GL3523 hub, sharing the upstream USB 3 bandwidth.
- Suitable for UVC cameras, USB-serial adapters, flash drives and input devices.
- Port power comes from a 5 V boost gated by GPIO 117.

## Unconfirmed

- Per-port current limit and over-current protection.
- Whether the Type-C port supports DisplayPort Alt Mode (not mentioned in the manual).
