#!/bin/bash

# Emit system telemetry as key\tvalue lines consumed by Model.parseKeyValue.
# Values are raw numbers/strings; the panel formats them for display.
#   temp_cpu    CPU Tctl in °C (integer)
#   temp_gpu    iGPU temp in °C (integer)
#   temp_disk   NVMe temp in °C (integer)
#   cpu_freq_avg  avg CPU freq across cores in MHz (integer)
#   cpu_freq_max  max CPU freq across cores in MHz (integer)
#   cpu_cores   logical CPU count (integer)
#   cpu_freq_boost_max  hardware ceiling with boost on, MHz (cpuinfo_max_freq;
#                       4400 on the Ryzen 9 4900HS)
#   cpu_freq_base_max   ceiling with boost off, MHz (scaling_max_freq, == bios_limit;
#                       3000 base clock on the 4900HS)
#   cpu_load    CPU utilization % over the refresh interval (integer, via cache)
#   gpu_freq    GPU sclk in MHz (integer, from amdgpu hwmon freq1_input)
#   gpu_mem_freq  GPU mclk in MHz (integer, active pp_dpm_mclk level)
#   gpu_power   GPU power in W (1 decimal string)
#   sys_power_w   whole-system power in W (1 decimal, BAT0 power_now)
#   sys_volt_v    battery pack voltage in V (1 decimal, BAT0)
#   gpu_load    GPU busy % (integer, instantaneous from gpu_busy_percent)
#   nvme_read   NVMe read throughput in MB/s (1 decimal, over refresh interval)
#   nvme_write  NVMe write throughput in MB/s (1 decimal, over refresh interval)
#   nvme_util   NVMe utilization % (integer, time doing I/O / elapsed)
#   ram_pct     used RAM % (integer)
#   ram_used    used RAM in GiB (string, from /proc/meminfo)
#   ram_total   total RAM in GiB (string)
#   swap_used   used swap in GiB (string)
#   swap_total  total swap in GiB (string)
#   disk_used   used root disk in GiB (string)
#   disk_total  total root disk in GiB (string)
#   disk_pct    used root disk % (integer)
#   fan_cpu     CPU fan RPM (integer)
#   fan_gpu     GPU fan RPM (integer)

for_hwmon() {
  # $1 = name match, prints matching hwmon dir if found
  for d in /sys/class/hwmon/hwmon*; do
    [[ -r "$d/name" ]] || continue
    if [[ $(<"$d/name") == "$1" ]]; then
      echo "$d"
      return 0
    fi
  done
  return 1
}

k10=$(for_hwmon k10temp)
amdgpu=$(for_hwmon amdgpu)
asus=$(for_hwmon asus)
nvme=$(for_hwmon nvme)

if [[ -n $k10 && -r "$k10/temp1_input" ]]; then
  printf 'temp_cpu\t%s\n' "$(( $(<"$k10/temp1_input") / 1000 ))"
fi
if [[ -n $amdgpu && -r "$amdgpu/temp1_input" ]]; then
  printf 'temp_gpu\t%s\n' "$(( $(<"$amdgpu/temp1_input") / 1000 ))"
fi
if [[ -n $nvme && -r "$nvme/temp1_input" ]]; then
  printf 'temp_disk\t%s\n' "$(( $(<"$nvme/temp1_input") / 1000 ))"
fi

# CPU speed: avg + max across policy*/scaling_cur_freq (kHz -> MHz).
if _freqs=$(cat /sys/devices/system/cpu/cpufreq/policy*/scaling_cur_freq 2>/dev/null); then
          read -r cpu_avg cpu_max cpu_n <<<"$(awk '{ s+=$1; if ($1>m) m=$1; n++ } END { if (n>0) printf "%d %d %d", s/n/1000, m/1000, n }' <<<"$_freqs")"
  [[ -n $cpu_avg ]] && printf 'cpu_freq_avg\t%s\n' "$cpu_avg"
  [[ -n $cpu_max ]] && printf 'cpu_freq_max\t%s\n' "$cpu_max"
  [[ -n $cpu_n ]] && printf 'cpu_cores\t%s\n' "$cpu_n"
fi

# Hardware ceilings for the 4900HS (and any other CPU via sysfs, no hardcoding):
# cpuinfo_max_freq includes boost, scaling_max_freq/bios_limit is the no-boost cap.
if [[ -r /sys/devices/system/cpu/cpufreq/policy0/cpuinfo_max_freq ]]; then
  printf 'cpu_freq_boost_max\t%s\n' "$(( $(</sys/devices/system/cpu/cpufreq/policy0/cpuinfo_max_freq) / 1000 ))"
fi
if [[ -r /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq ]]; then
  printf 'cpu_freq_base_max\t%s\n' "$(( $(</sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq) / 1000 ))"
fi

# GPU speed + power (amdgpu hwmon + pp_dpm_mclk active level).
if [[ -n $amdgpu ]]; then
  if [[ -r "$amdgpu/freq1_input" ]]; then
    printf 'gpu_freq\t%s\n' "$(( $(<"$amdgpu/freq1_input") / 1000000 ))"
  fi
  if [[ -r "$amdgpu/power1_input" ]]; then
    awk -v uw="$(<"$amdgpu/power1_input")" 'BEGIN { printf "gpu_power\t%.1f\n", uw/1000000 }'
  fi
fi
# Whole-system power draw + pack voltage (BAT0 hwmon, no root needed).
bat=$(for_hwmon BAT0)
if [[ -n $bat ]]; then
  if [[ -r "$bat/power1_input" ]]; then
    awk -v uw="$(<"$bat/power1_input")" 'BEGIN { printf "sys_power_w\t%.1f\n", uw/1000000 }'
  fi
  if [[ -r "$bat/in0_input" ]]; then
    awk -v mv="$(<"$bat/in0_input")" 'BEGIN { printf "sys_volt_v\t%.1f\n", mv/1000 }'
  fi
fi
for _mclk in /sys/class/drm/card*/device/pp_dpm_mclk; do
  [[ -r $_mclk ]] || continue
  if _active=$(awk '/\*/ { gsub(/[^0-9]/,"",$2); print $2; exit }' "$_mclk"); then
    [[ -n $_active ]] && printf 'gpu_mem_freq\t%s\n' "$_active" && break
  fi
done
for _busy in /sys/class/drm/card*/device/gpu_busy_percent; do
  [[ -r $_busy ]] || continue
  _pct=$(tr -dc '0-9' < "$_busy")
  [[ -n $_pct ]] && printf 'gpu_load\t%s\n' "$_pct" && break
done

awk '/^MemTotal:/ { t=$2 }
     /^MemAvailable:/ { a=$2 }
     /^SwapTotal:/ { st=$2 }
     /^SwapFree:/ { sf=$2 }
     END {
       used = t - a
       printf "ram_pct\t%d\n", used / t * 100
       printf "ram_used\t%.1fGiB\n", used / 1024 / 1024
       printf "ram_total\t%.1fGiB\n", t / 1024 / 1024
       if (st > 0) {
         printf "swap_used\t%.1fGiB\n", (st - sf) / 1024 / 1024
         printf "swap_total\t%.1fGiB\n", st / 1024 / 1024
       } else {
         printf "swap_used\t0GiB\n"
         printf "swap_total\t0GiB\n"
       }
     }' /proc/meminfo

df -P / 2>/dev/null | awk 'NR==2 {
     used = $3 / 1024 / 1024
     total = $2 / 1024 / 1024
     pct = $5
     gsub(/%/, "", pct)
     printf "disk_used\t%.1fGiB\n", used
     printf "disk_total\t%.1fGiB\n", total
     printf "disk_pct\t%d\n", pct
   }'

# CPU load + NVMe throughput as deltas vs the previous run.
# First run (no cache) only writes the baseline and emits nothing here.
STAT_CACHE="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/rog-g14-ga401-power-stat.cache"
_now=$(date +%s.%N 2>/dev/null || date +%s)
read -r _cu _cn _cs _ci _cio _cirq _csirq _cst _cgo _cgn <<<"$(awk '/^cpu / { print $2, $3, $4, $5, $6, $7, $8, $9, $10, $11; exit }' /proc/stat)"
_cpu_total=$((_cu+_cn+_cs+_ci+_cio+_cirq+_csirq+_cst))
_cpu_idle=$((_ci+_cio))
_nvme_stat=""
for _ns in /sys/block/nvme*/stat; do
  [[ -r "$_ns" ]] && _nvme_stat="$_ns" && break
done
_rs=0; _ws=0; _ioms=0
if [[ -n $_nvme_stat ]]; then
  read -r _rc _rm _rs _rms _wc _wm _ws _wms _ip _ioms _w < "$_nvme_stat"
fi
_new_cache=$(mktemp)
{
  printf 'ts %s\n' "$_now"
  printf 'cpu %s %s\n' "$_cpu_total" "$_cpu_idle"
  printf 'nvme %s %s %s\n' "${_rs:-0}" "${_ws:-0}" "${_ioms:-0}"
} > "$_new_cache"
if [[ -r $STAT_CACHE ]]; then
  _old_ts=""; _old_ct=""; _old_ci=""
  _or=0; _ow=0; _oio=0; _has_nvme=0
  while read -r _k _a _b _c; do
    case "$_k" in
      ts) _old_ts=$_a ;;
      cpu) _old_ct=$_a; _old_ci=$_b ;;
      nvme) _or=$_a; _ow=$_b; _oio=$_c; _has_nvme=1 ;;
    esac
  done < "$STAT_CACHE"
  _elapsed=$(awk -v a="$_now" -v b="$_old_ts" 'BEGIN { e=a-b; print (e>0?e:0) }')
  if awk -v e="$_elapsed" 'BEGIN { exit !(e>=0.4) }'; then
    _dt=$((_cpu_total-_old_ct)); _di=$((_cpu_idle-_old_ci))
    if (( _dt > 0 )); then
      _load=$(( 100*(_dt-_di)/_dt ))
      (( _load < 0 )) && _load=0; (( _load > 100 )) && _load=100
      printf 'cpu_load\t%s\n' "$_load"
    fi
    if [[ -n $_nvme_stat && $_has_nvme -eq 1 ]]; then
      _dr=$((_rs-_or)); _dw=$((_ws-_ow)); _dio=$((_ioms-_oio))
      (( _dr < 0 )) && _dr=0; (( _dw < 0 )) && _dw=0; (( _dio < 0 )) && _dio=0
      _r=$(awk -v d="$_dr" -v e="$_elapsed" 'BEGIN { printf "%.1f", d*512/e/1024/1024 }')
      _w2=$(awk -v d="$_dw" -v e="$_elapsed" 'BEGIN { printf "%.1f", d*512/e/1024/1024 }')
      _u=$(awk -v d="$_dio" -v e="$_elapsed" 'BEGIN { u=d/(e*1000)*100; if(u>100)u=100; if(u<0)u=0; printf "%d", u }')
      printf 'nvme_read\t%s\n' "$_r"
      printf 'nvme_write\t%s\n' "$_w2"
      printf 'nvme_util\t%s\n' "$_u"
    fi
  fi
fi
mv "$_new_cache" "$STAT_CACHE"

# F08:01 fan speeds from asus hwmon. fanN_label identifies cpu_fan/gpu_fan.
if [[ -n $asus ]]; then
  for n in 1 2; do
    in="$asus/fan${n}_input"
    [[ -r $in ]] || continue
    label="$asus/fan${n}_label"
    rpm=$(<"$in")
    if [[ -r $label && $(<"$label") == *cpu* ]]; then
      printf 'fan_cpu\t%s\n' "$rpm"
    elif [[ -r $label && $(<"$label") == *gpu* ]]; then
      printf 'fan_gpu\t%s\n' "$rpm"
    fi
  done
fi