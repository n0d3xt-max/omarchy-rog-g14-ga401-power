#!/bin/bash

# Emit the ASUS battery charge limit as key\tvalue lines consumed by
# Model.parseKeyValue:
#   charge_limit  current limit 20-100 (integer)
#   charge_limit_min minimum settable limit (integer)
#   charge_limit_max maximum settable limit (integer)

info=$(asusctl battery info 2>/dev/null)
limit=$(grep -o '[0-9]\+%' <<<"$info" | tr -d '%' | head -1)
[[ -n $limit ]] || exit 0

printf 'charge_limit\t%s\n' "$limit"
printf 'charge_limit_min\t20\n'
printf 'charge_limit_max\t100\n'
