#!/bin/bash

# Emit the firmware platform profile + power-profiles-daemon state as
# key\tvalue lines consumed by Model.parseKeyValue.
# asusd owns platform_profile now that PPD is masked; if PPD ever becomes
# active again (e.g. distro update) the panel shows a conflict warning.
#   platform_profile          current level (quiet/balanced/performance)
#   platform_profile_choices  supported levels, comma-joined
#   ppd_state                 active/inactive/masked/unknown

if [[ -r /sys/firmware/acpi/platform_profile ]]; then
  printf 'platform_profile\t%s\n' "$(cat /sys/firmware/acpi/platform_profile)"
fi
if [[ -r /sys/firmware/acpi/platform_profile_choices ]]; then
  printf 'platform_profile_choices\t%s\n' "$(tr ' ' ',' </sys/firmware/acpi/platform_profile_choices)"
fi
ppd_state=$(systemctl is-active power-profiles-daemon 2>/dev/null)
printf 'ppd_state\t%s\n' "${ppd_state:-unknown}"
