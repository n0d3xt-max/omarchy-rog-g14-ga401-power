#!/bin/bash

# Toggle CPU boost state directly when writable (via /etc/tmpfiles.d/cpu-boost.conf),
# falling back to pkexec only if sysfs node is not writable.
# Outputs the new state (0 or 1) after toggling.

BOOST_FILE="/sys/devices/system/cpu/cpufreq/boost"

if [[ ! -r "$BOOST_FILE" ]]; then
  echo "0"
  exit 1
fi

current=$(<"$BOOST_FILE")
target=$([[ "$current" == "1" ]] && echo "0" || echo "1")

if [[ -w "$BOOST_FILE" ]]; then
  echo "$target" > "$BOOST_FILE"
else
  pkexec bash -c "echo $target > /sys/devices/system/cpu/cpufreq/boost"
fi

cat "$BOOST_FILE"
