#!/bin/bash

# Graphics-mode switch entry point for the n0d3x.power panel: gfx-button click
# → gfx-switch.sh <mode> → Omarchy's safe toggle flow.
#
# NEVER call `supergfxctl -m ...` from the panel. A live mode change makes
# supergfxd SIGKILL every process holding /dev/nvidia0 — Hyprland included —
# then rmmod the nvidia stack; if anything still holds the module the switch
# dies halfway ("rmmod: ERROR: Module nvidia is in use" / "NVRM: ... non-zero
# usage count") and the desktop is left wrecked (see journald, Oct 9 21:57).
#
# omarchy-toggle-hybrid-gpu does it safely: it installs the Integrated-mode
# support files (supergfxd delay-start override + force-igpu sleep hook),
# rewrites /etc/supergfxd.conf and reboots — the mode applies at boot, never
# under the running session.
#
# The toggle acts on the *current* mode (Integrated → offers Hybrid, Hybrid →
# offers Integrated), so the requested mode must be the exact opposite of what
# supergfxd reports right now. Anything else is refused instead of silently
# switching to the wrong mode.

set -u

# Timestamped audit trail: every invocation is recorded so it's always
# provable afterwards whether the panel went through this safe path.
log() { echo "$(date -Is) $*" >> "${XDG_RUNTIME_DIR:-/tmp}/rog-g14-ga401-power-gfx.log" 2>/dev/null || true; }

target=${1:-}
log "invoked target=${target:-<none>}"

case "$target" in
  Integrated | Hybrid) ;;
  *)
    log "refused: unsupported mode '${target}'"
    echo "unsupported graphics mode: ${target:-<none>}" >&2
    exit 1
    ;;
esac

current=$(timeout --kill-after=1s 3s supergfxctl -g 2>/dev/null) || current=""
if [[ -z $current ]]; then
  log "refused: supergfxd not responding"
  echo "supergfxd is not responding (supergfxctl -g failed)" >&2
  exit 1
fi

# Already in the requested mode — nothing to do (no stray terminal popup).
if [[ $current == "$target" ]]; then
  log "no-op: already in $target"
  exit 0
fi

if [[ $current != Integrated && $current != Hybrid ]]; then
  log "refused: unknown current mode '$current'"
  echo "cannot switch from $current with omarchy-toggle-hybrid-gpu" >&2
  exit 1
fi

log "handoff: $current -> $target via omarchy-toggle-hybrid-gpu"
exec omarchy-launch-floating-terminal-with-presentation omarchy-toggle-hybrid-gpu
