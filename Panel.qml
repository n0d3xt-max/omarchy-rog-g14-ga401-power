import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.n0d3xt-max.rog-g14-ga401-power"
  ipcTarget: "io.github.n0d3xt-max.rog-g14-ga401-power"
  // manageIpc: false so this panel can own the single IpcHandler the target
  // permits — needed for the togglePercentage method below.
  manageIpc: false
  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
  property var batteryInfo: ({})
  property var batteryHealth: ({})
  property var chargeLimitInfo: ({})
  property var platformInfo: ({})
  property var systemInfo: ({})
  property var profiles: []
  property string activeProfile: ""
  property int profileIndex: 0
  property bool cursorActive: false
  readonly property bool showPercentage: setting("showPercentage", false) === true
  // With the percentage shown the button paints a text block wider than an
  // icon, so the open-panel mark takes the painted width instead of the
  // icon-sized fraction of the slot the fallback assumes.
  readonly property real openPanelIndicatorWidth: showPercentage && !button.vertical ? button.paintedContentWidth : 0
  readonly property bool batteryPresent: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent)
  }

// Graphics mode state from supergfxctl via bin/gfx.sh.
   property var dgpuInfo: ({})
  property var gfxInfo: ({})
   property var gfxModes: []
   property bool gfxHasPending: false
   property string gfxPendingMode: ""
   property string gfxPendingAction: ""
   property bool gfxRequiresLogout: false
   property string gfxRequestedMode: ""
   property string gfxLastError: ""
  // Fan curve state from asusctl via bin/fan-state.sh.
  property var fanInfo: ({})
  readonly property int fanRpmCpu: Model.numeric(systemInfo.fan_cpu)
  readonly property int fanRpmGpu: Model.numeric(systemInfo.fan_gpu)
  // CPU boost state from sysfs via bin/cpu-boost.sh.
  property var cpuBoostInfo: ({})

  function upowerStates() {
    return {
      Charging: UPowerDeviceState.Charging,
      Discharging: UPowerDeviceState.Discharging,
      FullyCharged: UPowerDeviceState.FullyCharged,
      PendingCharge: UPowerDeviceState.PendingCharge
    }
  }

  function selectProfileByDelta(delta) {
    profileIndex = Model.selectProfileIndex(profileIndex, delta, profiles)
  }

  function activateSelectedProfile() {
    if (profileIndex < 0 || profileIndex >= profiles.length) return
    setProfile(profiles[profileIndex])
  }

  function batteryIcon() {
    var device = UPower.displayDevice
    return Model.batteryIcon(device, root.discharging, upowerStates())
  }

  // Hero glyph follows the power source: wall plug on AC, live
  // battery-level icon (same set as the bar button) on battery.
  function powerSourceIcon() {
    if (root.discharging) return batteryIcon()
    return "󰚥"
  }

  // Hero title follows the power source.
  function powerSourceTitle() {
    return root.discharging ? "On Battery" : "AC Power"
  }

  function barTooltipText() {
    var parts = []
    var pct = Math.round(root.batteryFraction * 100) + "%"
    parts.push(root.powerSourceTitle() + " (" + pct + ")")
    if (root.activeProfile) parts.push(root.activeProfile)
    if (root.cpuBoostInfo.cpu_boost !== undefined) {
      parts.push("Boost " + (root.cpuBoostInfo.cpu_boost === "1" ? "ON" : "OFF"))
    }
    if (root.dgpuPresent()) {
      parts.push("dGPU " + (root.dgpuSuspended() ? "sleep" : "active"))
    }
    if (root.systemInfo.temp_cpu !== undefined) {
      parts.push(root.systemInfo.temp_cpu + "°C")
    }
    return parts.join(" · ")
  }

  function formatGhz(mhz) {
    var n = Model.numeric(mhz)
    if (!n) return "—"
    if (n >= 1000) return (n / 1000).toFixed(1) + " GHz"
    return Math.round(n) + " MHz"
  }

  function cpuSpeedText() {
    var avg = Model.numeric(root.systemInfo.cpu_freq_avg)
    var peak = Model.numeric(root.systemInfo.cpu_freq_max)
    // Hardware ceiling depends on the boost toggle (4900HS: 4400 on / 3000 off).
    // cpuBoostInfo comes from bin/cpu-boost.sh; fall back to the peak core
    // reading on machines where the ceiling sysfs nodes are missing.
    var boostOff = root.cpuBoostInfo.cpu_boost === "0"
    var cap = Model.numeric(boostOff ? root.systemInfo.cpu_freq_base_max : root.systemInfo.cpu_freq_boost_max)
    if (!avg && !cap && !peak) return "—"
    var s = formatGhz(avg || cap || peak)
    if (cap) s += " · max " + formatGhz(cap) + (boostOff ? " (boost off)" : "")
    else if (peak && peak !== avg) s += " · max " + formatGhz(peak)
    var cores = Model.numeric(root.systemInfo.cpu_cores)
    if (cores) s += " · " + cores + "c"
    return s
  }

  function gpuSpeedText() {
    var sclk = Model.numeric(root.systemInfo.gpu_freq)
    var mclk = Model.numeric(root.systemInfo.gpu_mem_freq)
    if (!sclk && !mclk) return "—"
    if (sclk && mclk) return Math.round(sclk) + " / " + Math.round(mclk) + " MHz"
    return Math.round(sclk || mclk) + " MHz"
  }

  function dgpuPresent() {
    return root.dgpuInfo.dgpu_state !== undefined && root.dgpuInfo.dgpu_state !== "absent"
  }

  function dgpuShortName() {
    var n = String(root.dgpuInfo.dgpu_name || "NVIDIA")
    return n.replace(/^NVIDIA\s+/, "").replace(/GeForce\s+/, "").replace(/\s+with Max-Q Design/, " Max-Q")
  }

  function cpuBoostSubtitle() {
    var boostOn = root.cpuBoostInfo.cpu_boost === "1"
    var cap = Model.numeric(boostOn ? root.systemInfo.cpu_freq_boost_max : root.systemInfo.cpu_freq_base_max)
    if (boostOn) return cap ? "ON · Up to " + formatGhz(cap) : "ON · Higher performance"
    return cap ? "OFF · Base " + formatGhz(cap) + " (cooler)" : "OFF · Lower temps"
  }

  function dgpuSuspended() {
    var s = root.dgpuInfo.dgpu_state
    return s === "suspended" || s === "suspending"
  }

  function dgpuMainText() {
    var d = root.dgpuInfo
    if (root.dgpuSuspended()) return "suspended (idle, 0 W)"
    var clk = Model.numeric(d.dgpu_clock)
    var mem = Model.numeric(d.dgpu_mem_clock)
    var s = clk ? Math.round(clk) + (mem ? " / " + Math.round(mem) : "") + " MHz" : "—"
    if (d.dgpu_power !== undefined) s += " · " + d.dgpu_power + " W"
    if (d.dgpu_temp !== undefined) s += " · " + d.dgpu_temp + "°C"
    return s
  }

  function dgpuVramPct() {
    var used = Model.numeric(root.dgpuInfo.dgpu_mem_used)
    var total = Model.numeric(root.dgpuInfo.dgpu_mem_total)
    return total > 0 ? Math.max(0, Math.min(100, used / total * 100)) : 0
  }

  function dgpuVramText() {
    var used = Model.numeric(root.dgpuInfo.dgpu_mem_used)
    var total = Model.numeric(root.dgpuInfo.dgpu_mem_total)
    if (!total) return "—"
    var s = (used / 1024).toFixed(2) + " / " + (total / 1024).toFixed(1) + " GiB"
    var mclk = Model.numeric(root.dgpuInfo.dgpu_mem_clock)
    if (mclk) s += " · " + Math.round(mclk) + " MHz"
    return s
  }

  function dgpuLoadText() {
    var d = root.dgpuInfo
    if (d.dgpu_load === undefined) return "load —"
    var s = "load " + d.dgpu_load + "%"
    if (d.dgpu_pstate !== undefined) s += " · " + d.dgpu_pstate
    return s
  }

  function ramMainText() {
    var used = root.systemInfo.ram_used || "—"
    var total = root.systemInfo.ram_total || "—"
    var s = used + " / " + total
    if (root.systemInfo.swap_total && root.systemInfo.swap_total !== "0GiB") {
      s += " · swap " + (root.systemInfo.swap_used || "0.0GiB")
    }
    return s
  }

  function nvmeTitleText() {
    var pct = root.systemInfo.disk_pct
    return pct !== undefined ? "NVMe · " + pct + "%" : "NVMe"
  }

  function nvmeMainText() {
    var used = root.systemInfo.disk_used
    var total = root.systemInfo.disk_total
    var r = root.systemInfo.nvme_read || "0.0"
    var w = root.systemInfo.nvme_write || "0.0"
    var io = "R " + r + " / W " + w + " MB/s"
    if (!used || !total) return io
    return used + " / " + total + " · " + io
  }

  function batteryCapacityText() {
    var full = root.batteryHealth.health_full
    var design = root.batteryHealth.health_design
    if (full && design) return full + " / " + design
    return root.batteryInfo.size || "—"
  }

  function batteryRateText() {
    var w = root.systemInfo.sys_power_w
    var v = root.systemInfo.sys_volt_v
    var rate = (w && w !== "0.0") ? (w + " W") : (root.batteryInfo.rate || "")
    if (rate && v) return rate + " · " + v + " V"
    if (rate) return rate
    if (v) return v + " V"
    return "—"
  }

  function loadColor(pct) {
    var n = Number(pct) || 0
    if (n >= 80) return Util.alpha(Commons.Color.urgent, 0.9)
    if (n >= 50) return Qt.rgba(0.9, 0.7, 0.2, 0.85)
    return root.bar ? root.bar.foreground : Commons.Color.foreground
  }

  function modeLabel() {
    var device = UPower.displayDevice
    return Model.modeLabel(device, root.discharging, upowerStates())
  }

  function profileIcon(name) {
    return Model.profileIcon(name)
  }

  readonly property bool fullyCharged: {
    var device = UPower.displayDevice
    return device && device.isPresent && device.state === UPowerDeviceState.FullyCharged && !root.chargeThresholdActive
  }
  readonly property bool discharging: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent && UPower.onBattery)
  }
  readonly property bool chargeThresholdActive: {
    var device = UPower.displayDevice
    return Model.chargeThresholdActive(device, root.discharging, upowerStates())
  }
  readonly property bool batteryFull: fullyCharged || (!root.discharging && batteryFraction >= 1)
  readonly property bool batteryFlowIdle: batteryFull || chargeThresholdActive

  // 0..1 charge level, used by the visual progress bar.
  readonly property real batteryFraction: {
    var d = UPower.displayDevice
    return Model.batteryFraction(d)
  }

  readonly property bool charging: {
    var d = UPower.displayDevice
    return d && d.isPresent && !UPower.onBattery && !root.batteryFlowIdle
  }

  readonly property color batteryFillColor: {
    return root.bar ? root.bar.foreground : Commons.Color.foreground
  }

  // Cute agent-flavored phrases shown in the hero status line, rotated on a
  // timer so the panel feels alive when current is flowing (either direction).
  readonly property var chargingPhrases: [
    "Pumping power",
    "Injecting electrons",
    "Pouring juice",
    "Amassing watts",
    "Hoarding joules",
    "Sucking volts",
    "Topping reserves",
    "Soaking amps",
    "Inhaling kilowatts"
  ]
  readonly property var onBatteryPhrases: [
    "Slurping power",
    "Spending joules",
    "Draining watts",
    "Burning electrons",
    "Sipping juice",
    "Spending coulombs",
    "Bleeding amps",
    "Guzzling volts",
    "Munching reserves"
  ]
  property int phraseIndex: 0

  // Whichever list is "active" given the current power state.
  readonly property var activePhrases: {
    if (fullyCharged) return []
    if (charging) return chargingPhrases
    if (discharging) return onBatteryPhrases
    return []
  }
  readonly property bool rotatingPhrases: activePhrases.length > 0

  readonly property string heroStatusText: {
    if (fullyCharged) return "Fully charged"
    if (rotatingPhrases) return activePhrases[phraseIndex % activePhrases.length]
    return modeLabel()
  }

  // Live telemetry (CPU/iGPU/RAM/disk/fans/dGPU): polled at 1 Hz while open.
  // These scripts are cheap sysfs reads; the dGPU one never wakes a suspended card.
  function refreshFast() {
    if (!batteryPresent) return
    if (!systemProc.running) systemProc.running = true
    if (!dgpuProc.running) dgpuProc.running = true
    if (!fanStateProc.running) fanStateProc.running = true
  }

  function refresh() {
    if (!batteryPresent) return
    refreshFast()

    if (!batteryProc.running) batteryProc.running = true
    if (!batteryHealthProc.running) batteryHealthProc.running = true
    if (!chargeLimitProc.running) chargeLimitProc.running = true
    if (!platformProc.running) platformProc.running = true
    if (!profilesProc.running) profilesProc.running = true
    if (!gfxProc.running) gfxProc.running = true
    if (!cpuBoostProc.running) cpuBoostProc.running = true
  }

  function updateKeyValue(raw, targetName) {
    var next = Model.parseKeyValue(raw)
    // Keep last known good data if a refresh briefly returns nothing — happens
    // around AC plug/unplug events. Avoids the section collapsing mid-transition.
    if (Object.keys(next).length === 0) return
    if (targetName === "battery") batteryInfo = next
    else if (targetName === "batteryHealth") batteryHealth = next
    else if (targetName === "chargeLimit") chargeLimitInfo = next
    else if (targetName === "platform") platformInfo = next
    else if (targetName === "system") systemInfo = next
    else if (targetName === "fan") fanInfo = next
    else if (targetName === "dgpu") dgpuInfo = next
    else if (targetName === "gfx") {
      gfxInfo = next
      var modes = String(next.gfx_modes || "").split(",")
      gfxModes = modes.filter(function(m) { return String(m).length > 0 })
      gfxHasPending = next.gfx_has_pending === "true"
      gfxPendingMode = next.gfx_pending_mode || ""
      gfxPendingAction = next.gfx_pending_action || ""
      gfxRequiresLogout = next.gfx_requires_logout === "true"
    }
    else if (targetName === "cpuBoost") cpuBoostInfo = next
  }

  function updateProfiles(raw) {
    var parsed = Model.parseProfiles(raw, profileIndex)
    // Same guard as battery: preserve the last known profile list across
    // transient empty payloads so the buttons don't blink out.
    if (parsed.profiles.length === 0) return
    profiles = parsed.profiles
    activeProfile = parsed.activeProfile
    profileIndex = parsed.profileIndex
    if (opened && !cursorActive) {
      var idx = profiles.indexOf(activeProfile)
      if (idx >= 0) profileIndex = idx
    }
  }

  function setProfile(profile) {
    if (!profile || actionProc.running) return
    actionProc.command = ["asusctl", "profile", "set", profile]
    actionProc.running = true
  }

  // Graphics switches must never hot-swap drivers under the running
  // session: supergfxd SIGKILLs every process holding /dev/nvidia0 —
  // Hyprland included — and an interrupted switch leaves the dGPU
  // half-unbound, wrecking the desktop (journald: Oct 9 21:57, "rmmod:
  // ERROR: Module nvidia is in use" / "NVRM: non-zero usage count").
  // bin/gfx-switch.sh validates the target against live supergfxd state
  // and hands off to omarchy-toggle-hybrid-gpu in a floating terminal,
  // which installs the Integrated-mode safety files and reboots cleanly
  // instead of switching live.
  function setGfxMode(mode) {
    if (!mode || gfxActionProc.running) return
    console.log("rog-g14-ga401-power: setGfxMode -> safe switch flow:", mode)
    var script = root.pluginDir + "/bin/gfx-switch.sh"
    root.gfxRequestedMode = mode
    root.gfxLastError = ""
    gfxActionProc.command = [script, String(mode)]
    gfxActionProc.running = true
  }

  function setChargeLimit(limit) {
    if (!limit || chargeLimitActionProc.running) return
    var script = root.pluginDir + "/bin/charge-limit-set.sh"
    chargeLimitActionProc.command = [script, String(limit)]
    chargeLimitActionProc.running = true
  }

  function setFanDuty(fan, duty) {
    if (!activeProfile) return
    var proc = fan === "gpu" ? fanGpuActionProc : fanCpuActionProc
    if (proc.running) return
    var numDuty = Math.round(Number(duty))
    var isAuto = isNaN(numDuty) || numDuty < 0
    var cleanDuty = isAuto ? 0 : (numDuty < 10 ? 0 : Math.min(100, numDuty))
    var patch = {}
    patch["fan_" + fan + "_enabled"] = isAuto ? "0" : "1"
    patch["fan_" + fan + "_duty"] = String(cleanDuty)
    root.fanInfo = Object.assign({}, root.fanInfo, patch)
    var script = root.pluginDir + "/bin/fan-set.sh"
    proc.command = [script, activeProfile, fan, isAuto ? "auto" : String(cleanDuty)]
    proc.running = true
  }

  function toggleCpuBoost() {
    if (cpuBoostActionProc.running) return
    var script = root.pluginDir + "/bin/cpu-boost-toggle.sh"
    cpuBoostActionProc.command = [script]
    cpuBoostActionProc.running = true
  }

  function togglePercentage() {
    root.settings = Object.assign({}, root.settings, { showPercentage: !root.showPercentage })
    if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, root.settings)
  }

  ShellIpc {
    target: "io.github.n0d3xt-max.rog-g14-ga401-power"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function togglePercentage() { root.togglePercentage() }
  }

  onOpenedChanged: {
    if (opened) {
      if (!batteryPresent) {
        Qt.callLater(function() { root.close() })
        return
      }

      refresh()
      var idx = profiles.indexOf(activeProfile)
      profileIndex = idx >= 0 ? idx : 0
      cursorActive = false
    }
  }

  onBatteryPresentChanged: if (!batteryPresent) close()
  Component.onCompleted: Qt.callLater(function() { root.refresh() })

  visible: batteryPresent
  implicitWidth: batteryPresent ? button.implicitWidth : 0
  implicitHeight: batteryPresent ? button.implicitHeight : 0

  Process {
    id: batteryProc
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "battery") }
  }

  Process {
    id: batteryHealthProc
    command: [root.pluginDir + "/bin/battery-health.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "batteryHealth") }
  }

  Process {
    id: chargeLimitProc
    command: [root.pluginDir + "/bin/charge-limit.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "chargeLimit") }
  }

  Process {
    id: chargeLimitActionProc
    onExited: root.refresh()
  }

  Process {
    id: platformProc
    command: [root.pluginDir + "/bin/platform-profile.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "platform") }
  }

  Process {
    id: profilesProc
    command: [root.pluginDir + "/bin/profiles.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateProfiles(text) }
  }

  Process {
    id: systemProc
    command: [root.pluginDir + "/bin/system-stats.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "system") }
  }

  Process {
    id: fanStateProc
    command: [root.pluginDir + "/bin/fan-state.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "fan") }
  }

  Process {
    id: dgpuProc
    command: [root.pluginDir + "/bin/dgpu-stats.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "dgpu") }
  }

  Process {
    id: gfxProc
    command: [root.pluginDir + "/bin/gfx.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "gfx") }
  }

  Process {
    id: cpuBoostProc
    command: [root.pluginDir + "/bin/cpu-boost.sh"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "cpuBoost") }
  }

  Process {
    id: cpuBoostActionProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: {
      root.cpuBoostInfo = Object.assign({}, root.cpuBoostInfo, { cpu_boost: text.trim() })
    }}
    onExited: root.refresh()
  }

  Process {
    id: actionProc
    onExited: root.refresh()
  }

  Process {
    id: gfxActionProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: {
      var output = text.trim()
      if (output.toLowerCase().includes("logout") || output.toLowerCase().includes("reboot")) {
        root.gfxHasPending = true
        root.gfxPendingMode = root.gfxRequestedMode
        root.gfxPendingAction = output
        root.gfxRequiresLogout = true
      }
      root.refresh()
    }}
    // Surface rejections (unsupported mode, wedged supergfxd) in the panel
    // instead of failing silently — stdout alone carries no error on failure.
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: {
      var err = text.trim()
      if (err.length > 0) root.gfxLastError = err.split("\n")[0]
    }}
    onExited: function(exitCode, exitStatus) {
      if (exitCode === 0) root.gfxLastError = ""
      else if (root.gfxLastError === "") root.gfxLastError = "graphics switch failed (exit " + exitCode + ")"
    }
  }

  Process {
    id: fanCpuActionProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.refresh() }
    onExited: root.refresh()
  }

  Process {
    id: fanGpuActionProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.refresh() }
    onExited: root.refresh()
  }

  // Slow tier (battery, profiles, charge limit, graphics mode...) every 5 s.
  Timer { interval: 5000; running: root.opened; repeat: true; onTriggered: root.refresh() }
  // Fast tier (live telemetry) every second.
  Timer { interval: 1000; running: root.opened; repeat: true; onTriggered: root.refreshFast() }

  // Rotate the status phrase while the panel is open and we're in a
  // rotating state (charging or on battery). The text swap is wrapped in a
  // fade so the changeover reads as one organism rather than a hard cut.
  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && root.rotatingPhrases
    repeat: true
    triggeredOnStart: false
    onTriggered: phraseSwap.restart()
  }

  SequentialAnimation {
    id: phraseSwap
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 0.0; duration: Style.duration(180); easing.type: Easing.OutQuad
    }
    ScriptAction {
      script: {
        var n = root.activePhrases.length
        if (n > 0) root.phraseIndex = (root.phraseIndex + 1) % n
      }
    }
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 1.0; duration: Style.duration(260); easing.type: Easing.InQuad
    }
  }

  // If we leave a rotating state mid-swap, halt the animation and snap back
  // to full opacity so "FULLY CHARGED" is legible immediately rather than
  // appearing dimmed.
  Connections {
    target: root
    function onRotatingPhrasesChanged() {
      if (!root.rotatingPhrases) {
        phraseSwap.stop()
        if (panel.loadedContent) panel.loadedContent.heroStatus.opacity = 1.0
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.batteryIcon()
    labelText: root.showPercentage && !vertical ? Math.round(root.batteryFraction * 100) + "%" : ""
    slotSize: Style.bar.iconSlot * (root.showPercentage && !vertical ? 2 : 1)
    tooltipText: root.barTooltipText()
    onPressed: function(b) {
      if (!root.batteryPresent) return
      if (b === Qt.RightButton) root.togglePercentage()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.batteryPresent
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias heroStatus: heroStatus
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dx !== 0) root.selectProfileByDelta(dx)
        else if (dy !== 0) root.selectProfileByDelta(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateSelectedProfile()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: contentHeight > height
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: column
          width: parent.width
          spacing: Style.space(14)

        // ---------- Hero: power glyph · title/status · percentage ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroPercent.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: root.powerSourceIcon()
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: 200 } }
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroPercent.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: root.powerSourceTitle()
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              id: heroStatus
              textFormat: Text.PlainText
              text: root.heroStatusText.toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }

          Text {
            id: heroPercent
            textFormat: Text.PlainText
            text: root.batteryInfo.percentage || "—"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.displayLarge
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: 200 } }
          }
        }

        // ---------- Battery progress bar ----------
        Item {
          width: parent.width
          implicitHeight: Style.space(8)

          Rectangle {
            id: barTrack
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
          }

          Rectangle {
            id: barFill
            anchors.left: barTrack.left
            anchors.verticalCenter: barTrack.verticalCenter
            height: barTrack.height
            radius: barTrack.radius
            color: root.batteryFillColor
            width: Math.max(barTrack.height, barTrack.width * root.batteryFraction)

            Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 220 } }

            // Subtle pulse while charging — visible signal that energy is flowing in.
            SequentialAnimation on opacity {
              running: root.charging && !root.fullyCharged && root.opened
              loops: Animation.Infinite
              alwaysRunToEnd: true
              NumberAnimation { from: 1.0; to: 0.55; duration: 950; easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.55; to: 1.0; duration: 950; easing.type: Easing.InOutSine }
            }
          }
        }

        // ---------- Battery stats ----------
        // Visibility is intentionally only gated by "we've ever loaded data" so
        // the section never collapses mid-transition. fullyCharged is *not* part
        // of the condition: UPower briefly reports FullyCharged on plug-in when
        // the battery sits above the charge-control start threshold, and we
        // refuse to flicker the whole panel for that ~1s window.
        Row {
          visible: root.batteryInfo.percentage !== undefined
          width: parent.width
          spacing: Style.space(20)

          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.spacing.labelGap
            InfoPair { label: "Capacity"; value: root.batteryCapacityText() }
            InfoPair {
              label: "Battery health"
              value: root.batteryHealth.health_pct !== undefined
                ? root.batteryHealth.health_pct + "%"
                : "—"
            }
          }

          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.spacing.labelGap
            InfoPair {
              label: root.chargeThresholdActive
                ? "Charge limit"
                : (root.discharging ? "Time left" : (root.batteryFlowIdle ? "Pack voltage" : "Time to full"))
              value: root.chargeThresholdActive
                ? (root.batteryInfo.threshold || "—")
                : (root.batteryFlowIdle
                   ? (root.systemInfo.sys_volt_v ? root.systemInfo.sys_volt_v + " V" : "—")
                   : (root.batteryInfo.time || "—"))
            }
            InfoPair {
              label: (root.chargeThresholdActive || root.batteryFull)
                ? "Battery state"
                : (root.discharging ? "Discharging" : "Charging")
              value: root.chargeThresholdActive
                ? "Holding"
                : (root.batteryFull ? "Idle (Full)" : root.batteryRateText())
            }
          }
        }

        // Charge limit presets (asusctl battery limit, no root needed).
        Row {
          visible: root.chargeLimitInfo.charge_limit !== undefined
          width: parent.width
          spacing: Style.space(6)

          InfoLabel {
            id: chargeLimitLabel
            text: "Charge limit"
            anchors.verticalCenter: parent.verticalCenter
          }

          Item { width: Math.max(0, parent.width - chargeLimitLabel.implicitWidth - chargeLimitRowInner.implicitWidth - parent.spacing * 2); height: 1 }

          Row {
            id: chargeLimitRowInner
            spacing: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter

            Repeater {
              model: ["60", "70", "80", "90", "100"]
              Button {
                required property var modelData
                text: modelData === "100" ? "Full" : modelData + "%"
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY
                bordered: true
                active: root.chargeLimitInfo.charge_limit === modelData
                onClicked: root.setChargeLimit(modelData)
              }
            }
          }
        }



        // ---------- Power profile picker + CPU boost ----------
        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: "POWER"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Row {
            id: profileRow
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: root.profiles.length > 0
              ? (width - spacing * (root.profiles.length - 1)) / root.profiles.length
              : 0

            Repeater {
              model: root.profiles
              Button {
                required property var modelData
                required property int index
                width: profileRow.cellWidth
                iconText: root.profileIcon(String(modelData))
                iconSize: Style.font.title
                text: String(modelData).charAt(0).toUpperCase() + String(modelData).slice(1)
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
                bordered: true
                active: root.activeProfile === modelData
                hasCursor: root.cursorActive && root.profileIndex === index
                onClicked: root.setProfile(modelData)
                onHovered: function(h) {
                  if (h) {
                    root.cursorActive = true
                    root.profileIndex = index
                  }
                }
              }
            }
          }

          Text {
            visible: root.platformInfo.ppd_state === "active"
            textFormat: Text.PlainText
            text: "power-profiles-daemon is active — may fight asusd"
            color: Qt.rgba(0.9, 0.7, 0.2, 1)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          Item {
            width: parent.width
            height: Style.space(40)

            Text {
              id: cpuBoostIcon
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: ""
              color: root.cpuBoostInfo.cpu_boost === "1"
                ? root.bar.foreground
                : Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title + Style.space(4)
            }

            ToggleSwitch {
              id: cpuBoostSwitch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              checked: root.cpuBoostInfo.cpu_boost === "1"
              busy: cpuBoostActionProc.running
              foreground: root.bar.foreground
              onToggled: root.toggleCpuBoost()
            }

            Column {
              anchors.left: cpuBoostIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: cpuBoostSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              Text {
                textFormat: Text.PlainText
                text: "CPU Boost"
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
                elide: Text.ElideRight
                width: parent.width
              }

              Text {
                textFormat: Text.PlainText
                text: root.cpuBoostSubtitle()
                color: Qt.darker(root.bar.foreground, 1.4)
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
                width: parent.width
              }
            }
          }
        }

        // ---------- Graphics mode switcher ----------
        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSeparator {
            foreground: root.bar.foreground
          }

          PanelSectionHeader {
            text: "GRAPHICS"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Row {
            id: gfxRow
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: root.gfxModes.length > 0
              ? (width - spacing * (root.gfxModes.length - 1)) / root.gfxModes.length
              : 0

            Repeater {
              model: root.gfxModes
              Button {
                required property var modelData
                width: gfxRow.cellWidth
                iconText: String(modelData) === "Integrated" ? "󰷩" : "󰔣"
                iconSize: Style.font.title
                text: String(modelData)
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
                bordered: true
                active: root.gfxInfo.gfx_mode === modelData || (root.gfxHasPending && root.gfxPendingMode === modelData)
                onClicked: root.setGfxMode(modelData)
              }
            }
          }

          InfoPair {
            visible: root.gfxHasPending
            label: "Pending"
            value: root.gfxPendingMode + (root.gfxRequiresLogout ? " (logout required)" : "")
          }
          Text {
            visible: root.gfxLastError !== ""
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.gfxLastError
            color: Commons.Color.urgent
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }

        // ---------- System telemetry ----------
        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSeparator {
            foreground: root.bar.foreground
          }

          PanelSectionHeader {
            text: "SYSTEM"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          StatBlock {
            title: "CPU"
            main: root.cpuSpeedText()
            loadPct: Model.numeric(root.systemInfo.cpu_load)
            loadText: root.systemInfo.cpu_load !== undefined ? "load " + root.systemInfo.cpu_load + "%" : "load —"
          }

          StatBlock {
            title: "iGPU · AMD Radeon"
            main: root.gpuSpeedText() + (root.systemInfo.gpu_power !== undefined ? " · " + root.systemInfo.gpu_power + " W" : "")
            loadPct: Model.numeric(root.systemInfo.gpu_load)
            loadText: root.systemInfo.gpu_load !== undefined ? "load " + root.systemInfo.gpu_load + "%" : "load —"
          }

          StatBlock {
            visible: root.dgpuPresent()
            title: "dGPU · " + root.dgpuShortName()
            main: root.dgpuMainText()
            showBar: !root.dgpuSuspended()
            loadPct: Model.numeric(root.dgpuInfo.dgpu_load)
            loadText: root.dgpuLoadText()
          }

          StatBlock {
            visible: root.dgpuPresent() && root.dgpuInfo.dgpu_mem_total !== undefined
            title: "dGPU VRAM"
            main: root.dgpuVramText()
            loadPct: root.dgpuVramPct()
            loadText: "used " + Math.round(root.dgpuVramPct()) + "%"
          }

          StatBlock {
            title: "RAM"
            main: root.ramMainText()
            loadPct: Model.numeric(root.systemInfo.ram_pct)
            loadText: root.systemInfo.ram_pct !== undefined ? "load " + root.systemInfo.ram_pct + "%" : "load —"
          }

          StatBlock {
            title: root.nvmeTitleText()
            main: root.nvmeMainText()
            loadPct: Model.numeric(root.systemInfo.nvme_util)
            loadText: "util " + (root.systemInfo.nvme_util || "0") + "%"
          }
        }

        // ---------- Thermals ----------
        Column {
          width: parent.width
          spacing: Style.space(12)

          PanelSeparator {
            foreground: root.bar.foreground
          }

          PanelSectionHeader {
            text: "THERMALS"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          // All temps in one row, separated from the fan sliders below.
          Row {
            id: tempRow
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: (width - spacing * 3) / 4

            Repeater {
              model: [
                { label: "CPU", value: root.systemInfo.temp_cpu, stateText: "" },
                { label: "IGPU", value: root.systemInfo.temp_gpu, stateText: "" },
                { label: "DGPU", value: root.dgpuInfo.dgpu_temp, stateText: root.dgpuSuspended() ? "sleep" : (!root.dgpuPresent() ? "off" : "") },
                { label: "NVME", value: root.systemInfo.temp_disk, stateText: "" }
              ]

              Column {
                required property var modelData
                width: tempRow.cellWidth
                spacing: 0

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: root.bar.foreground
                  opacity: 0.6
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.caption
                }

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: modelData.stateText !== "" ? modelData.stateText : ((modelData.value || "—") + "°C")
                  opacity: modelData.stateText !== "" ? 0.55 : 1.0
                  color: modelData.stateText !== "" ? root.bar.foreground
                         : Model.numeric(modelData.value) >= 80 ? Commons.Color.urgent
                         : Model.numeric(modelData.value) >= 60 ? Qt.rgba(0.9, 0.7, 0.2, 1)
                         : root.bar.foreground
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.title
                  font.bold: true
                }
              }
            }
          }

          FanGauge {
            label: "CPU FAN"
            rpm: root.fanRpmCpu
            maxRpm: 7200
            enabled: root.fanInfo.fan_cpu_enabled === 1 || root.fanInfo.fan_cpu_enabled === "1"
            duty: Model.numeric(root.fanInfo.fan_cpu_duty)
            onDutyApplied: function(duty) { root.setFanDuty("cpu", duty) }
          }

          FanGauge {
            label: "GPU FAN"
            rpm: root.fanRpmGpu
            maxRpm: 7800
            enabled: root.fanInfo.fan_gpu_enabled === 1 || root.fanInfo.fan_gpu_enabled === "1"
            duty: Model.numeric(root.fanInfo.fan_gpu_duty)
            onDutyApplied: function(duty) { root.setFanDuty("gpu", duty) }
          }
        }
        }
      }
    }
  }

  component FanGauge: Item {
    id: gauge
    property string label: ""
    property int rpm: 0
    property int maxRpm: 7200
    property bool enabled: false
    property real duty: 0
    property string rpmLabel: "RPM"

    readonly property bool liveCustom: fanSlider.dragging ? true : gauge.enabled
    readonly property int liveDuty: {
      var raw = Math.round(fanSlider.dragging ? fanSlider.liveValue : gauge.duty)
      return raw < 10 ? 0 : raw
    }
    readonly property int rpmPct: gauge.rpm > 0 ? Math.min(100, Math.round(gauge.rpm / gauge.maxRpm * 100)) : 0
    readonly property int effectivePct: gauge.liveCustom ? gauge.liveDuty : gauge.rpmPct

    signal dutyApplied(real duty)

    width: parent.width
    implicitHeight: gaugeColumn.implicitHeight

    Column {
      id: gaugeColumn
      width: parent.width
      spacing: Style.space(8)

      Item {
        width: parent.width
        implicitHeight: Math.max(fanLeftRow.implicitHeight, fanRightRow.implicitHeight)

        Row {
          id: fanLeftRow
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)

          Canvas {
            id: fanGlyph
            width: Style.space(16)
            height: Style.space(16)
            opacity: gauge.rpm > 0 ? 0.9 : 0.4
            transformOrigin: Item.Center
            anchors.verticalCenter: parent.verticalCenter

            property color iconColor: root.bar.foreground
            onIconColorChanged: requestPaint()

            onPaint: {
              var ctx = getContext("2d")
              ctx.reset()
              var cx = width / 2
              var cy = height / 2
              var r = Math.min(cx, cy) * 0.92

              ctx.fillStyle = iconColor
              ctx.translate(cx, cy)

              for (var i = 0; i < 4; i++) {
                ctx.beginPath()
                ctx.moveTo(0, -r * 0.22)
                ctx.bezierCurveTo(-r * 0.28, -r * 0.55, -r * 0.22, -r * 0.98, r * 0.08, -r * 0.98)
                ctx.bezierCurveTo(r * 0.42, -r * 0.98, r * 0.48, -r * 0.56, r * 0.18, -r * 0.38)
                ctx.quadraticCurveTo(r * 0.08, -r * 0.30, r * 0.14, -r * 0.18)
                ctx.closePath()
                ctx.fill()
                ctx.rotate(Math.PI / 2)
              }

              // Center hub ring
              ctx.beginPath()
              ctx.arc(0, 0, r * 0.33, 0, Math.PI * 2)
              ctx.fill()

              // Punch out exact center axle hole at (0, 0)
              ctx.globalCompositeOperation = "destination-out"
              ctx.beginPath()
              ctx.arc(0, 0, r * 0.15, 0, Math.PI * 2)
              ctx.fill()
            }

            FrameAnimation {
              running: root.opened && gauge.rpm > 0 && !Style.reduceMotion
              onTriggered: {
                // Spin speed scales continuously with actual RPM percentage (0.35 rev/s at idle up to 3.2 rev/s at 100% RPM)
                var ratio = Math.max(0.05, Math.min(1.2, gauge.rpm / gauge.maxRpm))
                var degPerSec = 100 + ratio * 1050
                fanGlyph.rotation = (fanGlyph.rotation + frameTime * degPerSec) % 360
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            text: gauge.label
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Row {
          id: fanRightRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: gauge.rpm > 0
              ? gauge.rpm + " " + gauge.rpmLabel + " · " + gauge.rpmPct + "%"
              : "idle · 0%"
            color: root.bar.foreground
            opacity: 0.65
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            anchors.verticalCenter: parent.verticalCenter
          }

          // Duty percentage / AUTO badge (click to reset to AUTO)
          Rectangle {
            id: badge
            width: Style.space(48)
            height: Style.space(20)
            radius: Math.max(Style.space(4), Style.cornerRadius)
            anchors.verticalCenter: parent.verticalCenter
            color: gauge.liveCustom
              ? (gauge.liveDuty >= 70 ? Qt.rgba(0.9, 0.3, 0.3, 0.85)
                 : gauge.liveDuty >= 40 ? Qt.rgba(0.9, 0.7, 0.2, 0.85)
                 : Qt.rgba(0.3, 0.8, 0.3, 0.85))
              : Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.15)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: gauge.liveCustom ? (gauge.liveDuty === 0 ? "OFF" : gauge.liveDuty + "%") : "AUTO"
              color: gauge.liveCustom ? "#fff" : Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.75)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            MouseArea {
              anchors.fill: parent
              enabled: gauge.enabled
              cursorShape: gauge.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: gauge.dutyApplied(-1)
            }
          }
        }
      }

      PanelSlider {
        id: fanSlider
        bar: root.bar
        minimum: 0
        maximum: 100
        step: 1
        integer: true
        tickCount: 0
        value: gauge.enabled ? gauge.duty : gauge.rpmPct
        width: parent.width
        trackColor: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
        fillColor: gauge.liveCustom
          ? (gauge.liveDuty >= 70 ? Qt.rgba(0.9, 0.3, 0.3, 0.65)
             : gauge.liveDuty >= 40 ? Qt.rgba(0.9, 0.7, 0.2, 0.65)
             : Qt.rgba(0.3, 0.8, 0.3, 0.65))
          : (gauge.rpmPct >= 70 ? Qt.rgba(0.9, 0.3, 0.3, 0.45)
             : gauge.rpmPct >= 40 ? Qt.rgba(0.9, 0.7, 0.2, 0.45)
             : Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.35))
        onReleased: function(v) { gauge.dutyApplied(v) }
        onRightClicked: {
          // Right-click returns the fan to automatic EC control.
          gauge.dutyApplied(-1)
        }
      }
    }
  }

  component StatBlock: Column {
    id: block
    property string title: ""
    property string main: ""
    property real loadPct: 0
    property string loadText: ""
    property bool showBar: true

    width: parent.width
    spacing: Style.space(6)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: block.title.toUpperCase()
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        anchors.verticalCenter: parent.verticalCenter
      }

      Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }

      Text {
        textFormat: Text.PlainText
        text: block.main
        color: root.bar.foreground
        opacity: 0.65
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    Row {
      visible: block.showBar
      width: parent.width
      spacing: Style.space(8)

      Item {
        width: Math.max(0, parent.width - parent.children[1].implicitWidth - parent.spacing)
        height: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
          anchors.fill: parent
          radius: height / 2
          color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
        }

        Rectangle {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          height: parent.height
          radius: parent.height / 2
          color: root.loadColor(block.loadPct)
          width: Math.max(parent.height, parent.width * Math.max(0, Math.min(100, block.loadPct)) / 100)
        }
      }

      Text {
        textFormat: Text.PlainText
        text: block.loadText
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        anchors.verticalCenter: parent.verticalCenter
      }
    }
  }

  component InfoPair: Row {
    property string label: ""
    property string value: ""

    width: parent.width
    spacing: Style.space(8)

    InfoLabel { text: label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    InfoValue { text: value }
  }

  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    opacity: 0.6
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  component InfoValue: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
}