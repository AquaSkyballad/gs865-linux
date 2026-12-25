# 温度传感

[English](../../../en/reference/hardware/thermal.md)

## 传感器

| 来源 | 说明 |
| --- | --- |
| SoC TSENS | SoC 内部多点温度(CPU/GPU/内存等)，由 `tsens` 控制器回报 |
| PM8150 / PM8150B / PM8150L | 每颗 PMIC 各自的片上温度(PMIC ADC die temp 通道) |
| 外部热敏通道 | 挂在 PMIC ADC(TM5)上的外部 NTC 通道，用于板级热点监测 |

## 实测情况

- SoC 与 PMIC 的片上温度可读，数值随负载变化。
- 外部热敏通道中有 3 路固定读到 −40 ℃：`conn-thermal`、`skin-msm-thermal`、`pm8150l-pcb-thermal`，属**未接 NTC 或未装配**的表现。
- PMIC ADC 的返回值需要按通道类型正确换算(电压/温度/比例)，否则会读到明显偏离的数值。

## 厂商侧行为

厂商固件里有一套温度到调频、限频的联动策略，但是目前Linux下还没有调频策略。
