#!/bin/bash

# Emit the current fan-curve state for the ACTIVE platform profile, as
# key\tvalue lines. Used to initialise the fan sliders in the panel.
#   fan_cpu_enabled  1 if the CPU fan custom curve is active
#   fan_cpu_duty     duty % of the first data point (flat curves share it)
#   fan_gpu_enabled  1 if the GPU fan custom curve is active
#   fan_gpu_duty     duty % of the first data point

active=""
if get=$(asusctl profile get 2>/dev/null); then
  active=$(awk -F': ' '/^Active profile:/ { print $2 }' <<<"$get")
fi
[[ -n $active ]] || exit 0

out=$(asusctl fan-curve --mod-profile "$active" --get-enabled 2>/dev/null)
[[ -n $out ]] || exit 0

parse() {
  # $1 = fan name (CPU/GPU); read matching line and print "enabled duty"
  while IFS= read -r line; do
    case "$line" in
      $1:*)
        enabled=$(sed -n "s/^$1: enabled: \([a-z]*\),.*/\1/p" <<<"$line")
        duty=$(sed -n "s/^$1: enabled: [a-z]*, [0-9]*c:\([0-9]*\)%.*/\1/p" <<<"$line")
        if [[ $enabled == true ]]; then
          printf 'fan_%s_enabled\t1\nfan_%s_duty\t%s\n' "$2" "$2" "${duty:-0}"
        else
          printf 'fan_%s_enabled\t0\nfan_%s_duty\t0\n' "$2" "$2"
        fi
        return 0
        ;;
    esac
  done <<<"$out"
}

parse CPU cpu
parse GPU gpu