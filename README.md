# ROG G14 (GA401) Power — Omarchy Shell Plugin

A custom `bar-widget` plugin for [Omarchy](https://omarchy.org/) designed for the **ASUS ROG Zephyrus G14 (`GA401` series)** — providing power profile switching, CPU boost control, battery charge limits, safe hybrid GPU switching, custom fan curves, and live hardware telemetry in a single top-bar panel.

> **Tested hardware:** Verified on **ASUS ROG Zephyrus G14 `GA401IV`** (AMD Ryzen 9 4900HS + NVIDIA GeForce RTX 2060 Max-Q, 2-fan cooling, Optimus Hybrid/Integrated graphics) running Omarchy (Arch Linux + Hyprland + Quickshell).

![ROG G14 (GA401) Power Panel Preview](preview.png)

---

## Features

- **Battery & Charge Control**
  - Live charge level, current full vs. design capacity (`Wh`), battery health `%`, pack voltage (`V`), and live wattage (`W`).
  - One-click ASUS battery charge limit presets (`60%`, `70%`, `80%`, `90%`, `Full`) via `asusctl`.
- **Power & CPU Boost**
  - `Quiet` / `Balanced` / `Performance` firmware profile switcher via `asusctl` with `power-profiles-daemon` conflict detection.
  - Instant **CPU Boost** toggle (`/sys/devices/system/cpu/cpufreq/boost`) showing live boost vs. base frequency ceilings from sysfs.
- **Safe Hybrid Graphics (`supergfxd`)**
  - Displays current `Integrated` / `Hybrid` graphics mode without waking a D3cold-suspended NVIDIA dGPU.
  - Mode switches hand off safely to Omarchy's `omarchy-toggle-hybrid-gpu` reboot flow instead of hot-unbinding NVIDIA under a live Wayland session.
- **Live System Telemetry (1 Hz while open)**
  - **CPU**: average frequency, active ceiling (boost on/off), core count, and utilization.
  - **iGPU (AMD Radeon)**: core/memory clocks, package power (`W`), and busy `%`.
  - **dGPU (NVIDIA)**: runtime D3 state (`suspended` at `0 W` without waking the card), clocks, power (`W`), temperature, P-state, load, and VRAM usage when active.
  - **RAM & NVMe**: memory + swap usage, root disk usage, and live NVMe read/write `MB/s` + I/O utilization.
- **Thermals & Custom Fan Curves**
  - 4-column thermal readout: `CPU` | `IGPU` | `DGPU` | `NVME`.
  - Dual **CPU FAN** and **GPU FAN** gauges with radially symmetric spinning icons scaled to real RPM, live `RPM · %` readout, and flat custom fan curve sliders via `asusctl`.
  - Dragging a fan slider **below 10%** sets a `0%` (`OFF`) curve; clicking the `[XX%]`/`[OFF]` badge (or right-clicking the slider) returns the fan to **`AUTO`** EC control.
- **Bar Status & Tooltip**
  - Right-click the bar icon to toggle battery percentage display.
  - Hovering shows a live summary (`Power source · Profile · Boost · dGPU state · CPU temp`).

---

## Hardware Compatibility

This plugin was **developed and tested on the ASUS ROG Zephyrus G14 `GA401IV` (2020)**.

| G14 Generation | Model Codes | Platform | Compatibility | Notes |
|---|---|---|---|---|
| **2020 G14 (1st Gen)** | **`GA401I`** (`GA401IV`, `GA401IU`, `GA401II`, `GA401IH`) | AMD Ryzen 4000HS + NVIDIA GTX 1650/1660 Ti / RTX 2060 Max-Q, 2 fans, no MUX | **Full (Tested on `GA401IV`)** | All features verified on `GA401IV`. |
| **2021 G14 (2nd Gen)** | **`GA401Q`** (`GA401QM`, `GA401QH`, `GA401QE`, `GA401QC`) | AMD Ryzen 5000HS + NVIDIA GTX 1650 / RTX 3050–3060, 2 fans, no MUX | **Expected Full (Untested)** | Same `GA401` chassis, `asusctl` 2-fan curves, `supergfxd` Optimus, AMD iGPU + NVIDIA dGPU. |
| **2022 G14 (3rd Gen)** | `GA402R` (`GA402RJ`, `GA402RK`) | AMD Ryzen 6000HS + **AMD RX 6700S/6800S** (all-AMD), 2 fans, MUX | **Partial (Not Recommended)** | `bin/dgpu-stats.sh` targets NVIDIA (`0x10de` / `nvidia-smi`), so AMD dGPU telemetry & MUX switching are not supported. |
| **2023 G14 (4th Gen)** | `GA402X` / `GA402N` (`GA402XV`, `GA402XI`, `GA402NU`, etc.) | AMD Ryzen 7000HS + NVIDIA RTX 4050–4090, 2 fans, MUX | **Partial (Untested)** | Profiles, boost, 2-fan curves, and NVIDIA telemetry work, but MUX mode (`AsusMuxDgpu`) is not exposed in the panel. |
| **2024+ G14 (5th+ Gen)** | `GA403U` / `GA403W` | AMD Ryzen 8000HS / AI 9 + NVIDIA RTX 40/50-series, **3 fans** (`cpu`/`gpu`/`mid`), MUX | **Not Supported** | Missing 3rd (`mid`) fan control and MUX switch support. |

---

## Prerequisites & System Dependencies

### 1. Required Packages (Arch Linux / Omarchy)

Install the ASUS control daemons and GPU utilities:

```bash
sudo pacman -S --needed \
  asusctl supergfxctl \
  nvidia-open-dkms nvidia-utils \
  upower
```

- **`asusctl` / `asusd`**: Required for power profiles (`Quiet`/`Balanced`/`Performance`), battery charge limits, and custom CPU/GPU fan curves.
- **`supergfxctl` / `supergfxd`**: Required for `Integrated` / `Hybrid` graphics mode reporting and switching.
- **`nvidia-utils` (`nvidia-smi`)**: Required for active NVIDIA dGPU telemetry (clocks, wattage, VRAM, P-state, temperature). Never invoked while the dGPU is runtime-suspended.
- **`upower`** & **`omarchy-battery-status`**: Provided by Omarchy for battery state and charge-threshold detection.
- **Core system utilities**: `bash`, `awk`, `sed`, `grep`, `df`, `coreutils` (`timeout`, `mktemp`), `systemd` (`systemctl`).

### 2. Enable Required Services & Mask `power-profiles-daemon`

`power-profiles-daemon` conflicts with `asusd` for ACPI platform profile ownership on ASUS laptops. Mask it and enable `asusd` and `supergfxd`:

```bash
sudo systemctl mask --now power-profiles-daemon.service
sudo systemctl enable --now asusd.service supergfxd.service
```

### 3. NVIDIA Runtime D3 (RTD3) Power Management (Turing / `GA401I`)

On Turing GPUs (RTX 2060 Max-Q / GTX 1660 Ti / GTX 1650 in the 2020 `GA401I`), fine-grained PCIe Runtime D3 power management defaults to off unless explicitly enabled. Create `/etc/modprobe.d/nvidia.conf`:

```ini
options nvidia_drm modeset=1
options nvidia NVreg_DynamicPowerManagement=0x02
```

Rebuild your initramfs (e.g., `sudo limine-mkinitcpio` or `sudo mkinitcpio -P`) and reboot so the dGPU properly enters D3cold (`suspended`, `0 W`) when idle.

### 4. Optional: Passwordless CPU Boost Toggle (Recommended)

By default, `/sys/devices/system/cpu/cpufreq/boost` is root-owned, so clicking **CPU Boost** falls back to `pkexec` (showing a Polkit password prompt).

To allow instant, passwordless toggling across reboots, create `/etc/tmpfiles.d/cpu-boost.conf`:

```bash
echo 'z /sys/devices/system/cpu/cpufreq/boost 0666 root root -' | sudo tee /etc/tmpfiles.d/cpu-boost.conf
sudo systemd-tmpfiles --create /etc/tmpfiles.d/cpu-boost.conf
```

### 5. Optional: Disable CPU Boost Automatically on Startup

To boot with CPU Boost off (keeping `GA401` temperatures and fan noise low by default), add this line to `~/.config/hypr/autostart.lua` (requires step 4 above):

```lua
o.launch_on_start("bash -c 'echo 0 > /sys/devices/system/cpu/cpufreq/boost'")
```

---

## Installation

### Via Omarchy CLI (Recommended)

```bash
omarchy plugin add https://github.com/n0d3xt-max/omarchy-rog-g14-ga401-power --enable
```

Disable the built-in generic power widget so you don't have two battery icons on the bar:

```bash
omarchy plugin disable omarchy.power
```

If the bar does not immediately pick up the new widget, reload the shell:

```bash
omarchy restart shell
```

### Manual Installation

```bash
git clone https://github.com/n0d3xt-max/omarchy-rog-g14-ga401-power \
  ~/.config/omarchy/plugins/io.github.n0d3xt-max.rog-g14-ga401-power
omarchy plugin enable io.github.n0d3xt-max.rog-g14-ga401-power right
omarchy plugin disable omarchy.power
omarchy restart shell
```

---

## Usage & Controls

- **Left-click** the bar icon: open / close the panel.
- **Right-click** the bar icon: toggle battery percentage next to the icon.
- **Fan sliders**:
  - Drag `10%–100%` to apply a flat custom fan curve for the active profile.
  - Drag **below `10%`** (`0–9%`) to turn the fan **`OFF`** (`0%`).
  - **Click the `[XX%]` / `[OFF]` badge** or **right-click the slider** to return the fan to **`AUTO`** EC control.
- **Keyboard navigation** (when open): arrow keys select power profile, `Enter` activates, `Esc` closes, `Tab` switches panels.
- **IPC commands**:
  ```bash
  omarchy-shell io.github.n0d3xt-max.rog-g14-ga401-power toggle
  omarchy-shell io.github.n0d3xt-max.rog-g14-ga401-power open
  omarchy-shell io.github.n0d3xt-max.rog-g14-ga401-power close
  omarchy-shell io.github.n0d3xt-max.rog-g14-ga401-power togglePercentage
  ```

---

## Removal / Uninstallation

1. Remove the plugin and re-enable the stock Omarchy power widget:
   ```bash
   omarchy plugin remove io.github.n0d3xt-max.rog-g14-ga401-power
   omarchy plugin enable omarchy.power right
   omarchy restart shell
   ```
2. *(Optional)* Remove the passwordless CPU boost tmpfiles rule and autostart entry if you configured them:
   ```bash
   sudo rm -f /etc/tmpfiles.d/cpu-boost.conf
   ```
   And remove the `cpufreq/boost` line from `~/.config/hypr/autostart.lua`.

---

## License

[MIT](LICENSE) © 2026 n0d3xt-max
