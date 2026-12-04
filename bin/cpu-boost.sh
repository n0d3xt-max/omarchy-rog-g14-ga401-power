#!/bin/bash

# Emit CPU boost state as key\tvalue lines consumed by Model.parseKeyValue:
#   cpu_boost      current boost state (0 or 1)
#   cpu_boost_available  whether boost control is available (true or false)

BOOST_FILE="/sys/devices/system/cpu/cpufreq/boost"

if [[ -r "$BOOST_FILE" ]]; then
  printf 'cpu_boost\t%s\n' "$(cat "$BOOST_FILE")"
  printf 'cpu_boost_available\ttrue\n'
else
  printf 'cpu_boost\t0\n'
  printf 'cpu_boost_available\tfalse\n'
fi
