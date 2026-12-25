# Network

[中文](../../../zh/reference/hardware/network.md)

## Wireless: Wi-Fi and Bluetooth share one combo chip

| Item | Value |
| --- | --- |
| Chip | QCA6391 (PCI ID `17cb:1101`; vendor firmware directory is named `qca6390`, same family) |
| Front end | QM42391 |
| Wi-Fi | Wi-Fi 6, 2×2 MIMO, 2.4 GHz + 5 GHz, 802.11a/b/g/n/ac/ax |
| Bluetooth | BT 5.1, same combo chip |
| Wi-Fi bus | PCIe (RC0, base `0x1c00000`) |
| Bluetooth bus | UART (SE at `0x998000`, child node `bluetooth` with compatible `qcom,qca6390-bt`), plus BT enable/wake GPIOs (vendor device tree) |
| Firmware | Wi-Fi: `amss.bin` / `m3.bin` / `board-2.bin` (BDF taken from `persist` in the machine's UFS); Bluetooth: `htbtfw20.tlv` + `htnv20.bin` (from `bluetooth_a` in the machine's UFS) |

## Wired: RTL8111H

| Item | Value |
| --- | --- |
| Chip | **Realtek RTL8111H** (PCI ID `10ec:8168`, same family as 8111/8168) |
| Bus | PCIe RC2 (base `0x1c10000`), single lane |
| Speed | 10/100/1000 Mbit/s auto-negotiation |
| Ports | Two RJ45 **in the design**; common SKUs solder only one, the other has only the footprint |
| MAC address | The board has no EEPROM for a MAC; the driver generates a random address |

## PCIe topology

| Controller | Base | Use |
| --- | --- | --- |
| RC0 | `0x1c00000` | QCA6391 (Wi-Fi) |
| RC1 | `0x1c08000` | Empty slot (suspected to be the unpopulated second Ethernet port) |
| RC2 | `0x1c10000` | RTL8111H (wired Ethernet) |

The vendor HDK device tree also carries `wil6210` (60 GHz) and similar nodes; those are most likely development-board leftovers.

## Cellular and antennas

| Item | Value |
| --- | --- |
| Cellular | Optional 5G M.2 B-key module (common SKUs do not have one) |
| SIM | One nano SIM slot |
| Antennas | Three on the panel: 2× Wi-Fi + 1× BT. If a cellular module is added, its antennas have to be routed out separately |
| GNSS | Provided by the cellular module |

The cellular module sits in the M.2 B-key socket on the main board, speaks USB 3.0, and connects to the GL3523 hub.

## Unconfirmed

- Which RJ45 port is populated on single-port SKUs (left or right), and the exact bill of missing parts.
