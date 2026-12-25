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

## USB gadget serial

When the Type-C port is attached to a host in device mode, an additional USB gadget serial port appears (`ttyGS0`), usable for login and for transferring small files.

## Notes

- Pushing long data streams through the RS232 port has hung the whole unit; short command exchanges are stable. Electrical causes (levels, ground loops) and UART FIFO handling are both plausible; treat it as an operational caveat only.
- RS485 details are still to be filled in.
