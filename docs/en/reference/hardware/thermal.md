# Thermal sensing

[中文](../../../zh/reference/hardware/thermal.md)

## Sensors

| Source | Notes |
| --- | --- |
| SoC TSENS | Multiple on-die points (CPU/GPU/memory), reported through the `tsens` controller |
| PM8150 / PM8150B / PM8150L | Per-PMIC die temperature through the PMIC ADC |
| External thermistor channels | NTC inputs on the PMIC ADC (TM5) intended for board hot spots |

## Sensor readings

- SoC and PMIC on-die temperatures are readable and track load.
- Three of the external thermistor channels read a constant -40 °C: `conn-thermal`, `skin-msm-thermal` and `pm8150l-pcb-thermal`, which is what an unpopulated or disconnected NTC looks like.
- PMIC ADC values have to be scaled per channel type (voltage, temperature, ratiometric); otherwise the numbers are visibly wrong.

For thermal management and frequency scaling, see [system support](../../features.md#soc).
