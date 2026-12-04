#!/bin/bash

# Emit battery health as key\tvalue lines consumed by Model.parseKeyValue.
# The ASUS EC on this board reports cycle_count=0 (UPower: charge-cycles N/A),
# so cycle count is unfixable — health (full vs design capacity) is shown instead.
#   health_pct    remaining capacity % (integer)
#   health_full   current full capacity in Wh (1 decimal)
#   health_design design capacity in Wh (1 decimal)

for bat in /sys/class/power_supply/BAT*; do
  [[ -r "$bat/energy_full" && -r "$bat/energy_full_design" ]] || continue
  full=$(<"$bat/energy_full")
  design=$(<"$bat/energy_full_design")
  (( design > 0 )) || continue
  awk -v f="$full" -v d="$design" 'BEGIN {
    printf "health_pct\t%d\n", f / d * 100
    printf "health_full\t%.1fWh\n", f / 1000000
    printf "health_design\t%.1fWh\n", d / 1000000
  }'
  exit 0
done
