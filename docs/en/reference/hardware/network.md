# Network

[中文](../../../zh/reference/hardware/network.md)

## Wireless: Wi-Fi and Bluetooth share one combo chip

| Item | Value |
| --- | --- |
| Chip | QCA6391 (PCI ID `17cb:1101`) |
| Front end | QM42391 |
| Wi-Fi | Wi-Fi 6, 2×2 MIMO, 2.4 GHz + 5 GHz, 802.11a/b/g/n/ac/ax |
| Bluetooth | BT 5.1, same combo chip |
| Wi-Fi bus | PCIe (RC0, base `0x1c00000`) |
| Bluetooth bus | UART (SE at `0x998000`, child node `bluetooth` with compatible `qcom,qca6390-bt`), plus BT enable/wake GPIOs (vendor device tree) |
| Software | [Radio firmware and calibration](../firmware/README.md) · [Linux board services](../linux/README.md#board-services) |

## Wired: RTL8111H

| Item | Value |
| --- | --- |
| Chip | **Realtek RTL8111H** (PCI ID `10ec:8168`, same family as 8111/8168) |
| Bus | PCIe RC2 (base `0x1c10000`), single lane |
| Speed | 10/100/1000 Mbit/s auto-negotiation |
| Ports | Two RJ45 **in the design**; common SKUs solder only one, the other has only the footprint |
| MAC address | The Ethernet driver assigns the address. The image does not override it or guarantee persistence across reboots. |

## PCIe topology

| Controller | Base | Use |
| --- | --- | --- |
| RC0 | `0x1c00000` | QCA6391 (Wi-Fi) |
| RC1 | `0x1c08000` | No device attached; board routing unconfirmed |
| RC2 | `0x1c10000` | RTL8111H (wired Ethernet) |

## Cellular and antennas

| Item | Value |
| --- | --- |
| Cellular | Optional 5G M.2 B-key module (common SKUs do not have one) |
| SIM | One nano SIM slot |
| Antennas | Three on the panel: 2× Wi-Fi + 1× BT. If a cellular module is added, its antennas have to be routed out separately |
| GNSS | Provided by the cellular module |

The M.2 B-key socket for the cellular module connects to the GL3523 hub over USB 3.0. It may also carry one PCIe lane. The mounting screw fits 2260 and 3060 modules. The board also has pads for a 2242 or 3042 mounting point.

## Unconfirmed

- Whether the M.2 socket provides a working PCIe link.
