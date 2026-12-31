# Audio

[中文](../../../zh/reference/hardware/audio.md)

## Components

| Part | Notes |
| --- | --- |
| Codec | **WCD9385** (separate part outside the module), reset on GPIO 32, 1.8 V IO from `vreg_s4a_1p8` |
| SoundWire | Three masters: `swr0` (`0x3250000`, WSA amplifiers), `swr1` (`0x3210000`, playback, WCD9380 RX `0,4`), `swr2` (`0x3230000`, capture, WCD9380 TX `0,3`) |
| Macros | LPASS RX, TX, WSA and VA macros, driven by ADSP firmware |
| Mic bias | Four MIC BIAS rails at 1.8 V |

> The device tree lists two WSA881x SoundWire devices. The corresponding amplifiers are not fitted.

## 3.5 mm jacks

The 3.5 mm headset jack uses the **CTIA 4-pole (TRRS)** pinout for stereo output and headset microphone input. The panel also has a separate 3.5 mm microphone input.

| Item | Value |
| --- | --- |
| Headset pinout | From tip to sleeve: left (L), right (R), ground (GND), microphone (MIC) |
| Separate microphone input | **3-pole**, for an external microphone; bias arrangement unconfirmed |
| Plug detection | WCD9385 MBHC with mechanical ground detection |
| Thresholds | The board DTS specifies 50 mV for headphones, 1700 mV for headsets and 75 / 150 / 237 / 500 mV for inline buttons |

## HDMI audio

HDMI audio does not go through a separate codec. LPASS sends it over **PRIMARY_MI2S_RX** straight into the bridge chip's I2S input, and the bridge embeds it in the HDMI stream:

| Item | Value |
| --- | --- |
| Path | LPASS MI2S (SD0, MCLK = GPIO 136) → bridge chip → HDMI |
| Format | S16_LE, 48 kHz, stereo |
| Vendor device tree | Also contains a `qcom,msm-hdmi-dba-codec-rx` node (HDMI DBA codec) alongside the MI2S path |

## Unconfirmed

- Output level of the headphone jack, and whether any impedance detection is implemented.
