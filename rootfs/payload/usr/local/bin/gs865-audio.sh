#!/bin/sh
# WCD9385 headphone routing. The card may register after this unit starts,
# so wait for it first.
i=0
while [ $i -lt 40 ]; do
    [ -e /proc/asound/card0 ] && break
    sleep 0.5
    i=$((i+1))
done
[ -e /proc/asound/card0 ] || exit 0
C=0
amixer -c $C cset "name=RX_CODEC_DMA_RX_0 Audio Mixer MultiMedia1" on >/dev/null 2>&1 || true
for ctl in "HPHL Switch" "HPHR Switch" "HPHL_COMP Switch" "HPHR_COMP Switch" "HPHL_RDAC Switch" "HPHR_RDAC Switch"; do
    amixer -c $C cset "name=$ctl" on >/dev/null 2>&1 || true
done
amixer -c $C cset "name=HPHL Volume" 18 >/dev/null 2>&1 || true
amixer -c $C cset "name=HPHR Volume" 18 >/dev/null 2>&1 || true
exit 0
