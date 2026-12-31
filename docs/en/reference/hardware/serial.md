# Serial ports

[中文](../../../zh/reference/hardware/serial.md)

## External serial ports

| Port | Form factor | Controller | Notes |
| --- | --- | --- | --- |
| RS232 | DB9 male (9-pin D-sub) | SE16 (UART @ `0x888000`, GPIO 50/51, QUP16) | Standard RS-232 levels through an on-board transceiver; unsoldered on common SKUs, parts must be added |
| RS485 | 3-pin | unconfirmed | Unsoldered on common SKUs, parts must be added |

## Debug UART

| Item | Value |
| --- | --- |
| Controller | SE12 (`ttyMSM0`), 115200 8N1 |
| Use | bootloader and kernel console |
| Level | **1.8 V**; do not connect 3.3 V TTL directly |
| Pads | T17 = TX, T16 = RX |

They are a pair of test points on the back of the main board, at the SOM edge.

[USB serial login](../linux/README.md#board-services) uses the USB-C data cable and needs no connection to the debug pads.

## Using the ports

Use RS-232 for short commands. Sustained transfers can hang the system. Use a network connection or a USB flash drive for file transfers.
