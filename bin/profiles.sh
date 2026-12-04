#!/bin/bash

# Emit ASUS platform power profiles as <name>\t<active> lines, mirroring the
# shape omarchy-powerprofiles-list uses so the panel's profile model is a
# drop-in. Profiles and activation come from asusctl (asusd).
#
#   Quiet\t0
#   Balanced\t1
#   Performance\t0

active=""
if get=$(asusctl profile get 2>/dev/null); then
  active=$(awk -F': ' '/^Active profile:/ { print $2 }' <<<"$get")
fi

while read -r name; do
  [[ -n $name ]] || continue
  if [[ $name == "$active" ]]; then
    printf '%s\t1\n' "$name"
  else
    printf '%s\t0\n' "$name"
  fi
done < <(asusctl profile list 2>/dev/null)