#!/bin/bash

# Fast (1 Hz) NVIDIA dGPU telemetry as key\tvalue lines for Model.parseKeyValue.
#   dgpu_state     active / suspended / absent (PCI runtime power state)
#   dgpu_name      marketing name (e.g. "NVIDIA GeForce RTX 2060 with Max-Q Design")
#   dgpu_power     board power draw in W
#   dgpu_clock     graphics clock MHz
#   dgpu_mem_clock memory clock MHz
#   dgpu_load      GPU utilization %
#   dgpu_temp      temperature °C
#   dgpu_mem_used / dgpu_mem_total   VRAM in MiB
#   dgpu_pstate    P0..P12
# nvidia-smi is NEVER called while the card is runtime-suspended: that would
# wake it (slow + burns battery). One nvidia-smi call per run, hard timeout.

pci=""
for d in /sys/bus/pci/devices/*; do
  [[ $(<"$d/vendor") == 0x10de ]] || continue
  [[ $(<"$d/class") == 0x03* ]] || continue
  pci=$d
  break
done

if [[ -z $pci ]]; then
  printf 'dgpu_state\tabsent\n'
  exit 0
fi

state=active
[[ -r $pci/power/runtime_status ]] && state=$(<"$pci/power/runtime_status")
printf 'dgpu_state\t%s\n' "$state"

# Identify common GA401 NVIDIA dGPUs from PCI device ID via sysfs (never wakes D3cold).
if [[ -r $pci/device ]]; then
  case "$(<"$pci/device")" in
    0x1f12) printf 'dgpu_name\tRTX 2060 Max-Q\n' ;;
    0x2191) printf 'dgpu_name\tGTX 1660 Ti Max-Q\n' ;;
    0x1f91|0x1f99|0x1f9d) printf 'dgpu_name\tGTX 1650\n' ;;
    0x2520|0x2560) printf 'dgpu_name\tRTX 3060\n' ;;
    0x25a0) printf 'dgpu_name\tRTX 3050 Ti\n' ;;
    0x25a2) printf 'dgpu_name\tRTX 3050\n' ;;
  esac
fi

[[ $state == suspended || $state == suspending ]] && exit 0

command -v nvidia-smi >/dev/null || exit 0
out=$(timeout 2 nvidia-smi \
  --query-gpu=name,power.draw,clocks.gr,clocks.mem,utilization.gpu,temperature.gpu,memory.used,memory.total,pstate \
  --format=csv,noheader,nounits 2>/dev/null | head -1) || exit 0
[[ -n $out ]] || exit 0

IFS=',' read -r name pw gr mem util temp mu mt ps <<<"$out"
trim() { local v="${1#"${1%%[![:space:]]*}"}"; printf '%s' "${v%"${v##*[![:space:]]}"}"; }
emit() { local v; v=$(trim "$2"); [[ -n $v && $v != "[N/A]" && $v != "N/A" ]] && printf '%s\t%s\n' "$1" "$v"; }
emit dgpu_name "$name"
emit dgpu_power "$pw"
emit dgpu_clock "$gr"
emit dgpu_mem_clock "$mem"
emit dgpu_load "$util"
emit dgpu_temp "$temp"
emit dgpu_mem_used "$mu"
emit dgpu_mem_total "$mt"
emit dgpu_pstate "$ps"
