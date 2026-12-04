#!/bin/bash

# Apply a custom fan curve for one fan on one profile via asusctl.
#   $1 = profile (Quiet/Balanced/Performance)
#   $2 = fan (cpu/gpu)
#   $3 = duty percent 0-100 (< 10 turns fan off at 0%), or "auto" / negative to disable custom curve

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <profile> <cpu|gpu> <duty 0-100|auto>" >&2
  exit 1
fi

profile=$1
fan=$2
duty=$3

case "$fan" in
  cpu|gpu) ;;
  *) echo "fan must be cpu or gpu" >&2; exit 1 ;;
esac

if [[ $duty == "auto" ]] || (( duty < 0 )); then
  asusctl fan-curve --mod-profile "$profile" --fan "$fan" --enable-fan-curve false
  exit $?
fi

(( duty < 10 )) && duty=0
(( duty > 100 )) && duty=100

# 8 point flat curve at the requested duty across the stock temp ladder.
# Set data first, then enable separately (asusctl bug: combined command doesn't enable).
data="20c:${duty}%,44c:${duty}%,47c:${duty}%,50c:${duty}%,53c:${duty}%,56c:${duty}%,60c:${duty}%,98c:${duty}%"
asusctl fan-curve --mod-profile "$profile" --fan "$fan" --data "$data"
asusctl fan-curve --mod-profile "$profile" --fan "$fan" --enable-fan-curve true
exit $?