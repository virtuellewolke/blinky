#!/bin/bash
# Set all physical NICs "up" (copper, SFP, ...), recheck every 10 s
while true; do
  for n in /sys/class/net/*; do
    i=${n##*/}
    [ "$i" = lo ] && continue
    [ -e "$n/device" ] || continue
    ip link set "$i" up 2>/dev/null
  done
  sleep 10
done
