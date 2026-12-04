#!/bin/bash

# Emit graphics mode state from supergfxctl as key\tvalue lines consumed by
# Model.parseKeyValue:
#   gfx_mode            current mode (Integrated / Hybrid / Dedicated)
#   gfx_modes           comma-joined modes offered as buttons (from
#                       supergfxctl -s, minus Vfio — not panel-switchable)
#   gfx_pending_mode    pending mode change awaiting logout (empty if none)
#   gfx_pending_action  pending user action message (empty if none)
#   gfx_requires_logout whether the pending change needs a logout

# Run the four supergfxctl queries in parallel (each is a D-Bus round trip) and
# cap them with a timeout so a hung daemon can't stall the whole panel refresh.
_gd=$(mktemp -d)
for _f in g:-g s:-s P:-P p:-p; do
  timeout 2 supergfxctl "${_f#*:}" >"$_gd/${_f%%:*}" 2>/dev/null &
done
wait
mode="$(<"$_gd/g")"
supported="$(<"$_gd/s")"
pending_mode="$(<"$_gd/P")"
pending_action="$(<"$_gd/p")"
rm -rf "$_gd"
# Sentinel normalization: supergfxctl reports "Unknown" for no pending mode
# and "No action required" for no pending action — both mean "nothing pending",
# so collapse them to empty to keep the panel's Pending row hidden.
[[ $pending_mode == Unknown ]] && pending_mode=""
[[ $pending_action == "No action required" ]] && pending_action=""

# supergfxctl -s prints something like: "[Integrated, Hybrid]"
modes="$(sed 's/^\[//; s/\]$//; s/, */,/g' <<<"$supported" | tr -d '[:space:]')"
# Drop Vfio: supergfxctl advertises it whenever vfio_enable is set (Omarchy's
# Integrated-mode setup does this), but omarchy-toggle-hybrid-gpu only handles
# Integrated ⇄ Hybrid — there is no safe panel flow for Vfio, so the button
# would only ever error. gfx-switch.sh still refuses it as defense in depth.
modes="$(tr ',' '\n' <<<"$modes" | grep -vx 'Vfio' | paste -sd,)"

requires_logout="false"
has_pending="false"
if [[ -n $pending_mode && $pending_mode != "$mode" ]]; then
  has_pending="true"
  case "$pending_action" in
    *"logout"*|*"Logout"*|*"reboot"*|*"Reboot"*) requires_logout="true" ;;
  esac
fi

printf 'gfx_mode\t%s\n' "$mode"
printf 'gfx_modes\t%s\n' "$modes"
printf 'gfx_pending_mode\t%s\n' "$pending_mode"
printf 'gfx_pending_action\t%s\n' "$pending_action"
printf 'gfx_requires_logout\t%s\n' "$requires_logout"
printf 'gfx_has_pending\t%s\n' "$has_pending"