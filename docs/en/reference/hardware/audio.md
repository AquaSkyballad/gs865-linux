# Audio

[中文](../../../zh/reference/hardware/audio.md)

## Components

| Part | Notes |
| --- | --- |
| Codec | **WCD9385** (separate part outside the module), reset on GPIO 32, 1.8 V IO from `vreg_s4a_1p8` |
| SoundWire | Three masters: `swr0` (`0x3250000`, WSA amplifiers), `swr1` (`0x3210000`, playback, WCD9380 RX `0,4`), `swr2` (`0x3230000`, capture, WCD9380 TX `0,3`) |
| Macros | LPASS RX, TX, WSA and VA macros, driven by ADSP firmware |
| Mic bias | Four MIC BIAS rails at 1.8 V |

> Note: the device tree declares two WSA881x SoundWire devices, but the board has no amplifier at all; those nodes are leftovers.

## 3.5 mm jacks

The panel exposes **two separate 3.5 mm jacks**: one headphone output and one microphone input. They do not share a single 4-pole connector.

| Item | Value |
| --- | --- |
| Headphone output | **3-pole**: left / right / ground, analog output only, no microphone return |
| Microphone input | **3-pole**, for an external microphone; bias arrangement unconfirmed |
| Plug detection | WCD9385 MBHC with mechanical ground detection; a 3-pole plug can only report "plugged in", not headset versus headphone |
| Thresholds | The board DTS lists headphone 50 mV, headset 1700 mV, mic buttons 75 / 150 / 237 / 500 mV … — these are codec capabilities that the 3-pole jacks on this box do not use |

## HDMI audio

HDMI audio does not go through a separate codec. LPASS sends it over **PRIMARY_MI2S_RX** straight into the bridge chip's I2S input, and the bridge embeds it in the HDMI stream:

| Item | Value |
| --- | --- |
| Path | LPASS MI2S (SD0, MCLK = GPIO 136) → bridge chip → HDMI |
| Format | S16_LE, 48 kHz, stereo (the combination verified so far) |
| Vendor device tree | Also contains a `qcom,msm-hdmi-dba-codec-rx` node (HDMI DBA codec) alongside the MI2S path |

## Unconfirmed

- Output level of the headphone jack, and whether any impedance detection is implemented.
