import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Top-right global row. Left click opens the system overview, right click
// opens the shared display settings for both rows.
BarWidget {
  id: root
  moduleName: "seedcm.system-info-global"

  property var snapshot: ({})
  property bool hasSnapshot: false
  property bool infoOpen: false
  property bool settingsOpen: false
  property bool shortcutHelpOpen: false
  property int panelColumn: 0
  property int panelFocusIndex: 0
  property int panelGlobalIndex: 0
  property int panelViewIndex: 0
  property bool panelEditing: false
  property int panelRevision: 0
  property real infoX: 0
  property real infoY: 0
  readonly property string appVersion: hasSnapshot && snapshot.app ? String(snapshot.app.version || "") : ""
  property int shortcutSelection: 0
  property var panelModel: []
  property int settingsSelection: 0
  property double clockNow: Date.now()
  property string infoKey: ""
  property var mergedState: null
  property var mergedOrderState: null

  property var globalEntry: ({})
  property var focusEntry: ({})
  property string dockGlobal: "right"
  property string dockFocus: "left"

  Timer {
    interval: 500
    running: root.shortcutHelpOpen
    repeat: true
    onTriggered: root.panelRevision += 1
  }

  readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/system-info/state.json"
  readonly property string shellPath: (Quickshell.env("XDG_CONFIG_HOME")
    || ((Quickshell.env("HOME") || "") + "/.config")) + "/omarchy/shell.json"

  readonly property var cpu: hasSnapshot ? (snapshot.cpu || ({})) : ({})
  readonly property var gpu: hasSnapshot ? (snapshot.gpu || ({})) : ({})
  readonly property var mem: hasSnapshot ? (snapshot.memory || ({})) : ({})
  readonly property var disk: hasSnapshot ? (snapshot.disk || ({})) : ({})
  readonly property var net: hasSnapshot ? (snapshot.network || ({})) : ({})
  readonly property var netProcess: hasSnapshot ? (net.process || ({})) : ({})
  readonly property var disp: hasSnapshot ? (snapshot.display || null) : null
  readonly property var win: hasSnapshot ? (snapshot.window || null) : null
  readonly property var proc: hasSnapshot ? (snapshot.process || ({})) : ({})
  readonly property var fps: hasSnapshot ? (snapshot.fps || ({})) : ({})

  readonly property bool hasFps: fresh && fps.available === true && isNum(fps.value)
  readonly property real fpsValue: hasFps ? Number(fps.value) : 0
  readonly property real focusCpuPercent: (focusCpuValue >= 0 && Number(cpu.cores) > 0) ? Number(focusCpuValue) / Number(cpu.cores) : -1
  readonly property real focusCpuValue: fresh && isNum(cpu.process_percent) ? Number(cpu.process_percent) : -1
  readonly property real focusGpuValue: fresh && isNum(gpu.process_percent) ? Number(gpu.process_percent) : -1

  readonly property bool rowVisible: showFlag(globalEntry, "rowVisible")
  readonly property bool focusRowVisible: showFlag(focusEntry, "rowVisible")
  readonly property bool merged: {
    if (mergedState !== null) return mergedState
    var value = root.setting("merged", false)
    return value === true || String(value).toLowerCase() === "true"
  }
  readonly property string mergedOrder: mergedOrderState !== null
    ? mergedOrderState
    : String(root.setting("mergedOrder", "globalTop"))
  readonly property int mergedRowHeight: Math.max(12, Math.floor(barSize / 2))
  readonly property int mergedGlobalFont: Math.max(8, Math.min(16, rowFont("global")))
  readonly property int mergedFocusFont: Math.max(8, Math.min(16, rowFont("focus")))
  readonly property real mergedGlobalScale: mergedGlobalFont / 14
  readonly property real mergedFocusScale: mergedFocusFont / 14
  readonly property bool mergedVisible: merged && (rowVisible || focusRowVisible)
  readonly property int mergedRows: (rowVisible ? 1 : 0) + (focusRowVisible ? 1 : 0)
  readonly property int mergedGlobalY: !rowVisible || !focusRowVisible ? 0
    : (mergedOrder === "focusTop" ? mergedRowHeight : 0)
  readonly property int mergedFocusY: !focusRowVisible || !rowVisible ? 0
    : (mergedOrder === "focusTop" ? 0 : mergedRowHeight)

  readonly property bool showFocusName: showFlag(focusEntry, "showName")
  readonly property bool showFocusPid: showFlag(focusEntry, "showPid")
  readonly property bool showFocusCpu: showFlag(focusEntry, "showCpu")
  readonly property bool showFocusGpu: showFlag(focusEntry, "showGpu")
  readonly property bool showFocusNet: showFlag(focusEntry, "showNet")
  readonly property bool showFocusFps: showFlag(focusEntry, "showFps")

  readonly property real focusWarnProcessCpu: entryNumber(focusEntry, "warnProcessCpu", 70)
  readonly property real focusWarnGpu: entryNumber(focusEntry, "warnGpu", 90)
  readonly property real focusWarnTemp: entryNumber(focusEntry, "warnTemp", 80)
  readonly property real focusWarnNetMBps: entryNumber(focusEntry, "warnNetMBps", 0)
  readonly property real focusNetMBps: (Number(netProcess.rx_bps || 0) + Number(netProcess.tx_bps || 0)) / 1048576
  readonly property real focusWarnFps: entryNumber(focusEntry, "warnFps", 0)
  readonly property bool warnFocusCpu: (focusWarnProcessCpu > 0 && focusCpuPercent >= 0 && focusCpuPercent >= focusWarnProcessCpu)
    || (focusWarnTemp > 0 && isNum(cpu.temperature_c) && Number(cpu.temperature_c) >= focusWarnTemp)
  readonly property bool warnFocusGpu: (focusWarnGpu > 0 && focusGpuValue >= 0 && focusGpuValue >= focusWarnGpu)
    || (focusWarnTemp > 0 && globalGpuTemp >= 0 && globalGpuTemp >= focusWarnTemp)
  readonly property bool warnFocusNet: focusWarnNetMBps > 0 && focusNetMBps >= focusWarnNetMBps
  readonly property bool warnFocusFps: focusWarnFps > 0 && hasFps && fpsValue < focusWarnFps

  readonly property bool fresh: hasSnapshot
    && isNum(snapshot.generated_at)
    && (clockNow / 1000 - Number(snapshot.generated_at)) < 6

  readonly property real globalGpuPercent: isNum(gpu.global_percent)
    ? Number(gpu.global_percent)
    : (isNum(gpu.system_percent) ? Number(gpu.system_percent) : -1)
  readonly property real globalGpuTemp: isNum(gpu.global_temperature_c)
    ? Number(gpu.global_temperature_c)
    : (isNum(gpu.temperature_c) ? Number(gpu.temperature_c) : -1)
  readonly property real globalMemPercent: isNum(mem.system_percent)
    ? Number(mem.system_percent) : -1
  readonly property real globalNetMBps: (Number(net.rx_bps || 0) + Number(net.tx_bps || 0)) / 1048576

  readonly property real warnCpu: Number(root.setting("warnCpu", 90))
  readonly property real warnGpu: Number(root.setting("warnGpu", 90))
  readonly property real warnMem: Number(root.setting("warnMem", 90))
  readonly property real warnTemp: Number(root.setting("warnTemp", 80))
  readonly property real warnDisk: Number(root.setting("warnDisk", 90))
  readonly property real warnNetMBps: Number(root.setting("warnNetMBps", 0))

  readonly property bool warnGlobalCpu: (warnCpu > 0 && isNum(cpu.system_percent) && Number(cpu.system_percent) >= warnCpu)
    || (warnTemp > 0 && isNum(cpu.temperature_c) && Number(cpu.temperature_c) >= warnTemp)
  readonly property bool warnGlobalGpu: (warnGpu > 0 && globalGpuPercent >= 0 && globalGpuPercent >= warnGpu)
    || (warnTemp > 0 && globalGpuTemp >= 0 && globalGpuTemp >= warnTemp)
  readonly property bool warnGlobalMem: warnMem > 0 && globalMemPercent >= 0 && globalMemPercent >= warnMem
  readonly property bool warnGlobalDisk: (warnDisk > 0 && isNum(disk.busy_percent) && Number(disk.busy_percent) >= warnDisk)
    || (warnTemp > 0 && isNum(disk.temperature_c) && Number(disk.temperature_c) >= warnTemp)
  readonly property bool warnGlobalNet: warnNetMBps > 0 && globalNetMBps >= warnNetMBps

  readonly property bool showGlobalRow: showFlag(globalEntry, "rowVisible")
  readonly property bool showFocusRow: showFlag(focusEntry, "rowVisible")
  readonly property bool showCpu: showFlag(globalEntry, "showCpu")
  readonly property bool showGpu: showFlag(globalEntry, "showGpu")
  readonly property bool showDisk: showFlag(globalEntry, "showDisk")
  readonly property bool showMem: showFlag(globalEntry, "showMem")
  readonly property bool showNet: showFlag(globalEntry, "showNet")
  readonly property bool showRes: showFlag(globalEntry, "showRes")

  readonly property real baseFont: Style.font.body
  readonly property real currentFont: {
    var value = entryNumber(globalEntry, "fontSize", 0)
    return Math.max(9, Math.min(16, value > 0 ? value : baseFont))
  }
  readonly property real fontScale: currentFont / 14
  readonly property int metricFont: Math.round(currentFont)
  readonly property int metricHeight: Math.max(12, Math.min(barSize - 2, Math.round(currentFont * 1.3)))
  readonly property real gapPx: Math.max(0, Math.min(24, entryNumber(globalEntry, "gap", 4)))
  readonly property int refreshMs: Math.max(250, Math.min(10000, Math.round(entryNumber(globalEntry, "refreshMs", 1000))))

  readonly property color uiFg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string uiFont: root.bar ? root.bar.fontFamily : Style.font.family

  implicitWidth: root.merged
    ? (root.mergedVisible ? mergedStack.width + Style.space(14) : 0)
    : (root.rowVisible ? metrics.width + Style.space(14) : 0)
  implicitHeight: root.merged
    ? (root.mergedVisible ? barSize : 0)
    : (root.rowVisible ? barSize : 0)

  function isNum(value) {
    return value !== null && value !== undefined && !isNaN(Number(value))
  }

  function fmt(value, digits) {
    if (!isNum(value)) return "—"
    return Commons.I18n.formatNumber(Number(value), digits === undefined ? 1 : digits)
  }

  function bytesShort(value) {
    if (!isNum(value)) return "—"
    var units = ["B", "K", "M", "G", "T"]
    var number = Number(value)
    var unit = 0
    while (number >= 1024 && unit < units.length - 1) {
      number /= 1024
      unit += 1
    }
    return Commons.I18n.formatNumber(number, unit === 0 ? 0 : 1) + units[unit]
  }

  function rateShort(value) {
    if (!isNum(value)) return "—"
    var number = Number(value)
    if (number >= 1048576) return Commons.I18n.formatNumber(number / 1048576, 1) + "M/s"
    if (number >= 1024) return Commons.I18n.formatNumber(number / 1024, 0) + "K/s"
    return Commons.I18n.formatNumber(number, 0) + "B/s"
  }

  function tempSuffix(value) {
    return isNum(value) && Number(value) >= 0 ? " " + fmt(value, 0) + "°" : ""
  }

  function shortName(value) {
    var text = String(value === null || value === undefined ? "" : value)
    return text.length > 18 ? text.slice(0, 17) + "…" : text
  }

  function focusProcNameText() {
    if (!win) return "󰣆 " + strings.t("noWindow")
    return "󰣆 " + shortName(proc.name || win.class || "")
  }

  function focusPidText() {
    if (!win) return "󰟷 --"
    return "󰟷 " + String(win.pid || "--")
  }

  function coreCountText(value) {
    var cores = Number(value) / 100
    if (!isNum(value) || cores < 0) return "--"
    return Math.abs(cores - Math.round(cores)) < 0.05 ? String(Math.round(cores)) : fmt(cores, 1)
  }

  function corePercentText() {
    var values = cpu.cores_percent || []
    if (!values.length) return ""
    var lines = []
    var row = []
    for (var i = 0; i < values.length; i++) {
      row.push((i < 10 ? " " : "") + String(i) + " " + (isNum(values[i]) ? fmt(values[i], 0) : "--") + "%")
      if (row.length === 4 || i === values.length - 1) {
        lines.push(row.join("   "))
        row = []
      }
    }
    return lines.join("
")
  }

  function focusCpuText() {
    if (!(focusCpuValue >= 0)) return "󰘚 --"
    return "󰘚 " + coreCountText(focusCpuValue) + "/" + fmt(cpu.cores, 0)
      + " " + fmt(focusCpuPercent, 1) + "%" + tempSuffix(cpu.temperature_c)
  }

  function focusGpuText() {
    if (!(focusGpuValue >= 0)) return "󰟽 --"
    var global = globalGpuPercent >= 0 ? fmt(globalGpuPercent, 0) + "%" : "--"
    return "󰟽 " + fmt(focusGpuValue, 0) + "%/" + global + tempSuffix(globalGpuTemp)
  }

  function viewEntries() {
    var rows = []
    function action(key, label, command) {
      var run = function() { root.executeShortcut(command) }
      var noop = function() {}
      rows.push({ key: key, label: label, state: strings.t("pressEnter"), left: noop, right: noop, activate: run, action: true })
    }
    action("1", strings.t("overview"), "overview")
    action("2", strings.t("globalInfo") + " · " + strings.t("cpu") + " · " + strings.t("details"), "info:globalCpu")
    action("3", strings.t("globalInfo") + " · " + strings.t("gpu") + " · " + strings.t("details"), "info:globalGpu")
    action("4", strings.t("globalInfo") + " · " + strings.t("disk") + " · " + strings.t("details"), "info:globalDisk")
    action("5", strings.t("globalInfo") + " · " + strings.t("memory") + " · " + strings.t("details"), "info:globalMem")
    action("6", strings.t("globalInfo") + " · " + strings.t("network") + " · " + strings.t("details"), "info:globalNet")
    action("7", strings.t("globalInfo") + " · " + strings.t("resolution") + " · " + strings.t("details"), "info:globalRes")
    action("A", strings.t("focusInfo") + " · " + strings.t("showName") + " · " + strings.t("details"), "info:focusName")
    action("B", strings.t("focusInfo") + " · PID · " + strings.t("details"), "info:focusPid")
    action("C", strings.t("focusInfo") + " · " + strings.t("cpu") + " · " + strings.t("details"), "info:focusCpu")
    action("D", strings.t("focusInfo") + " · " + strings.t("gpu") + " · " + strings.t("details"), "info:focusGpu")
    action("E", strings.t("focusInfo") + " · " + strings.t("network") + " · " + strings.t("details"), "info:focusNet")
    action("F", strings.t("focusInfo") + " · FPS · " + strings.t("details"), "info:focusFps")
    return rows
  }

  function focusKey(label) {
    var f = strings.t("focusInfo")
    if (label === f + " · " + strings.t("showFocusRow")) return "1"
    if (label === f + " · " + strings.t("showName")) return "2"
    if (label === f + " · PID") return "3"
    if (label === f + " · " + strings.t("showCpu")) return "4"
    if (label === f + " · " + strings.t("showGpu")) return "5"
    if (label === f + " · " + strings.t("showNet")) return "6"
    if (label === f + " · " + strings.t("showFps")) return "7"
    if (label === f + " · " + strings.t("gap")) return "G"
    if (label === f + " · " + strings.t("fontSize")) return "F"
    if (label === f + " · " + strings.t("refresh")) return "R"
    if (label === strings.t("dock") + " · " + f) return "D"
    return ""
  }

  function globalKey(label) {
    var g = strings.t("globalInfo")
    if (label === strings.t("mergeRows")) return "1"
    if (label === strings.t("mergedView")) return "2"
    if (label === g + " · " + strings.t("showGlobalRow")) return "3"
    if (label === g + " · " + strings.t("showCpu")) return "4"
    if (label === g + " · " + strings.t("showGpu")) return "5"
    if (label === g + " · " + strings.t("showDisk")) return "6"
    if (label === g + " · " + strings.t("showMem")) return "7"
    if (label === g + " · " + strings.t("showNet")) return "8"
    if (label === g + " · " + strings.t("showRes")) return "9"
    if (label === g + " · " + strings.t("gap") || label === strings.t("mergedView") + " · " + strings.t("gap")) return "G"
    if (label === g + " · " + strings.t("fontSize") || label === strings.t("mergedView") + " · " + strings.t("fontSize")) return "F"
    if (label === g + " · " + strings.t("refresh") || label === strings.t("mergedView") + " · " + strings.t("refresh")) return "R"
    if (label === strings.t("dock") + " · " + g) return "D"
    return ""
  }

  function panelColumns() {
    var _revision = root.panelRevision
    var focus = []
    var global = []
    var f = strings.t("focusInfo")
    var rows = root.settingsRows()
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (row.label.indexOf(f + " · ") === 0 || row.label === strings.t("dock") + " · " + f) {
        row.key = root.focusKey(row.label)
        focus.push(row)
      } else {
        row.key = root.globalKey(row.label)
        global.push(row)
      }
    }
    return [focus, global, root.viewEntries()]
  }

  function panelOffset(column) {
    if (column <= 0) return 0
    if (column === 1) return root.panelColumns()[0].length
    return root.panelColumns()[0].length + root.panelColumns()[1].length
  }

  function panelEntries(column) {
    var columns = root.panelColumns()
    return columns[Math.max(0, Math.min(2, column))] || []
  }

  function panelSwitch(delta) {
    var columns = root.panelColumns()
    var current = 0
    for (var c = 1; c < 3; c++) {
      if (root.shortcutSelection >= root.panelOffset(c)) current = c
    }
    var next = Math.max(0, Math.min(2, current + delta))
    root.shortcutSelection = root.panelOffset(next)
  }

  function runPanelKey(column, key) {
    var entries = root.panelColumns()[column] || []
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].key === key) {
        if (entries[i].activate) entries[i].activate()
        return
      }
    }
  }

  function flagCurrent(section, flag) {
    if (section === "focus") return root.showFocusFlag(flag)
    var values = {
      showCpu: root.showCpu, showGpu: root.showGpu, showDisk: root.showDisk,
      showMem: root.showMem, showNet: root.showNet, showRes: root.showRes
    }
    return values[flag] === true
  }

  function executeShortcut(command) {
    root.shortcutHelpOpen = false
    if (command === "settings") {
      root.openSettings()
    } else if (command === "overview") {
      Qt.callLater(function() { root.openInfo("") })
    } else if (command === "merge") {
      root.leaveShortcutMode()
      root.setMerged(!root.merged)
    } else if (command === "order") {
      root.leaveShortcutMode()
      root.setMergedOrder(root.mergedOrder === "focusTop" ? "globalTop" : "focusTop")
    } else if (command === "focusRow") {
      root.leaveShortcutMode()
      root.setFlag("focus", "rowVisible", !root.showFocusRow)
    } else if (command === "globalRow") {
      root.leaveShortcutMode()
      root.setFlag("global", "rowVisible", !root.showGlobalRow)
    } else if (command.indexOf("info:") === 0) {
      var key = command.substring(5)
      Qt.callLater(function() { root.openInfo(key) })
    } else if (command.indexOf("toggle:") === 0) {
      root.leaveShortcutMode()
      var parts = command.split(":")
      var section = parts[1]
      var flag = parts[2]
      root.setFlag(section, flag, !root.flagCurrent(section, flag))
    }
  }

  function panelSelection(column) {
    if (column === 0) return root.panelFocusIndex
    if (column === 1) return root.panelGlobalIndex
    return root.panelViewIndex
  }

  function panelSetSelection(column, value) {
    var entries = root.panelEntries(column)
    var index = Math.max(0, Math.min(Math.max(0, entries.length - 1), value))
    if (column === 0) root.panelFocusIndex = index
    else if (column === 1) root.panelGlobalIndex = index
    else root.panelViewIndex = index
  }

  function panelSelectionEntry() {
    var entries = root.panelEntries(root.panelColumn)
    return entries[root.panelSelection(root.panelColumn)]
  }

  function shortcutMove(dy) {
    if (root.panelEditing) return
    root.panelSetSelection(root.panelColumn, root.panelSelection(root.panelColumn) + dy)
  }

  function shortcutAdjust(delta) {
    if (!root.panelEditing) {
      root.panelColumn = Math.max(0, Math.min(2, root.panelColumn + delta))
      root.panelSetSelection(root.panelColumn, root.panelSelection(root.panelColumn))
      return
    }
    var entry = root.panelSelectionEntry()
    if (!entry) return
    if (delta < 0) entry.left()
    else entry.right()
  }

  function panelConfirm() {
    if (root.panelEditing) {
      root.panelEditing = false
      return
    }
    var entry = root.panelSelectionEntry()
    if (!entry) return
    if (entry.action) entry.activate()
    else root.panelEditing = true
  }

  function panelEscape() {
    if (root.panelEditing) {
      root.panelEditing = false
      return
    }
    root.exitShortcutHelp()
  }

  function networkProcessList() {
    var list = netProcess.processes || []
    var parts = []
    for (var i = 0; i < list.length; i++)
      parts.push(String(list[i].name || "?") + "(" + String(list[i].pid) + ", " + String(list[i].sockets || 0) + " sockets)")
    return parts.join(", ")
  }

  function focusNetText() {
    if (netProcess.available !== true || Number(netProcess.sockets || 0) <= 0)
      return "󰛳 --"
    return "󰛳 ↓" + rateShort(netProcess.rx_bps) + " ↑" + rateShort(netProcess.tx_bps)
  }

  function focusFpsText() {
    return "󰓅 " + (hasFps ? fmt(fpsValue, 0) : "--")
  }

  function showFlag(entry, key) {
    var value = entry ? entry[key] : undefined
    return value !== false && String(value) !== "false"
  }

  function entryNumber(entry, key, fallback) {
    var value = entry ? entry[key] : undefined
    if (value === undefined || value === null || value === "") return fallback
    var number = Number(value)
    return isNaN(number) ? fallback : number
  }

  function sharedNumber(key, fallback) {
    var globalValue = entryNumber(globalEntry, key, undefined)
    if (globalValue !== undefined) return globalValue
    var focusValue = entryNumber(focusEntry, key, undefined)
    return focusValue !== undefined ? focusValue : fallback
  }

  function parseShell(raw) {
    try {
      var data = JSON.parse(raw)
      var layout = (data.bar || {}).layout || {}
      var foundGlobal = null
      var foundFocus = null
      var globalSection = ""
      var focusSection = ""
      for (var section in layout) {
        var entries = layout[section]
        if (!Array.isArray(entries)) continue
        for (var i = 0; i < entries.length; i++) {
          var entry = entries[i]
          if (!entry || !entry.id) continue
          if (entry.id === "seedcm.system-info-global") {
            foundGlobal = entry
            globalSection = section
          }
          if (entry.id === "seedcm.system-info") {
            foundFocus = entry
            focusSection = section
          }
        }
      }
      if (foundGlobal) globalEntry = foundGlobal
      if (foundFocus) focusEntry = foundFocus
      if (globalSection) dockGlobal = globalSection
      if (focusSection) dockFocus = focusSection
    } catch (error) {
    }
  }

  function copyEntry(entry, key, value) {
    var copy = {}
    for (var item in entry) copy[item] = entry[item]
    copy[key] = value
    return copy
  }

  function runBarSet(pluginId, key, value, asJson) {
    if (!root.bar) return
    var command = "omarchy bar set " + pluginId + " " + key + " " + String(value)
      + (asJson ? " --json" : "")
    root.bar.run(command)
  }

  function setFlag(section, key, value) {
    if (section === "global") {
      globalEntry = copyEntry(globalEntry, key, value)
      runBarSet("seedcm.system-info-global", key, String(value), true)
    } else {
      focusEntry = copyEntry(focusEntry, key, value)
      runBarSet("seedcm.system-info", key, String(value), true)
    }
  }

  function setSharedNumber(key, value) {
    globalEntry = copyEntry(globalEntry, key, value)
    focusEntry = copyEntry(focusEntry, key, value)
    runBarSet("seedcm.system-info-global", key, String(value), true)
    runBarSet("seedcm.system-info", key, String(value), true)
  }

  function rowNumber(section, key, fallback) {
    var entry = section === "global" ? globalEntry : focusEntry
    return entryNumber(entry, key, fallback)
  }

  function rowFont(section) {
    var value = rowNumber(section, "fontSize", 0)
    return Math.round(Math.max(9, Math.min(16, value > 0 ? value : baseFont)))
  }

  function rowGap(section) {
    return Math.max(0, Math.min(24, Math.round(rowNumber(section, "gap", 4))))
  }

  function rowRefresh(section) {
    return Math.max(250, Math.min(10000, Math.round(rowNumber(section, "refreshMs", 1000))))
  }

  function setRowNumber(section, key, value) {
    if (section === "global") {
      globalEntry = copyEntry(globalEntry, key, value)
      runBarSet("seedcm.system-info-global", key, String(value), true)
    } else {
      focusEntry = copyEntry(focusEntry, key, value)
      runBarSet("seedcm.system-info", key, String(value), true)
    }
  }

  function rowTitle(section) {
    var onLeft = section === "global" ? dockGlobal === "left" : dockFocus === "left"
    var side = onLeft ? strings.t("leftRow") : strings.t("rightRow")
    var role = section === "global" ? strings.t("globalRow") : strings.t("focusRow")
    return side + " · " + role
  }

  function setMerged(value) {
    mergedState = value
    if (value) {
      setSharedNumber("fontSize", rowNumber("global", "fontSize", 0))
      setSharedNumber("gap", rowGap("global"))
      setSharedNumber("refreshMs", rowRefresh("global"))
    }
    setFlag("global", "merged", value)
    setFlag("focus", "barHidden", value)
  }

  function setMergedOrder(value) {
    mergedOrderState = value
    globalEntry = copyEntry(globalEntry, "mergedOrder", value)
    runBarSet("seedcm.system-info-global", "mergedOrder", value, false)
  }

  function moveDock(pluginId, side) {
    if (!root.bar) return
    if (side === "left") {
      root.bar.run("omarchy bar move " + pluginId + " --section left --after omarchy.workspaces")
    } else {
      root.bar.run("omarchy bar move " + pluginId + " --section right --index 0")
    }
    if (pluginId.indexOf("global") >= 0) dockGlobal = side
    else dockFocus = side
  }

  function globalCpuText() {
    var value = isNum(cpu.system_percent) ? fmt(cpu.system_percent, 0) + "%" : "--"
    return "󰘚 " + value + tempSuffix(cpu.temperature_c)
  }

  function globalGpuText() {
    var value = globalGpuPercent >= 0 ? fmt(globalGpuPercent, 0) + "%" : "--"
    return "󰟽 " + value + tempSuffix(globalGpuTemp)
  }

  function globalDiskText() {
    var rate = Number(disk.system_read_bps || 0) + Number(disk.system_write_bps || 0)
    var text = "󰋊 " + rateShort(rate)
    if (isNum(disk.busy_percent)) text += " " + fmt(disk.busy_percent, 0) + "%"
    return text + tempSuffix(disk.temperature_c)
  }

  function globalMemText() {
    if (!isNum(mem.system_total_bytes)) return "󰍛 --"
    return "󰍛 " + bytesShort(mem.system_used_bytes) + "/" + bytesShort(mem.system_total_bytes)
  }

  function globalNetText() {
    return "󰛳 ↓" + rateShort(net.rx_bps) + " ↑" + rateShort(net.tx_bps)
  }

  function globalResText() {
    if (!disp) return "󰍹 --"
    return "󰍹 " + String(disp.width) + "×" + String(disp.height)
      + "@" + fmt(disp.refresh_hz, 0)
  }

  function tooltipText() {
    if (!fresh) return strings.t("daemonDown")
    var parts = []
    if (isNum(cpu.system_percent)) parts.push(strings.t("cpu") + " " + fmt(cpu.system_percent, 0) + "%")
    if (isNum(cpu.temperature_c)) parts.push(fmt(cpu.temperature_c, 0) + "°C")
    if (globalGpuPercent >= 0) parts.push(strings.t("gpu") + " " + fmt(globalGpuPercent, 0) + "%")
    if (globalGpuTemp >= 0) parts.push(fmt(globalGpuTemp, 0) + "°C")
    if (isNum(mem.system_percent)) parts.push(strings.t("memory") + " " + fmt(mem.system_percent, 0) + "%")
    if (isNum(net.rx_bps)) parts.push("↓" + rateShort(net.rx_bps) + " ↑" + rateShort(net.tx_bps))
    if (disp) parts.push(String(disp.width) + "×" + String(disp.height))
    return sanitize(parts.join("  ·  "))
  }

  function sanitize(value) {
    return String(value === null || value === undefined ? "" : value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
  }

  function applyState(raw) {
    if (!raw) {
      hasSnapshot = false
      snapshot = ({})
      return
    }
    try {
      var parsed = JSON.parse(raw)
      if (parsed && parsed.schema === 1) {
        snapshot = parsed
        hasSnapshot = true
      }
    } catch (error) {
    }
  }

  function openInfo(metric) {
    leaveShortcutMode()
    infoKey = typeof metric === "string" ? metric : ""
    infoOpen = true
    settingsOpen = false
    leaveSettingsMode()
    cursorProcess.running = true
  }

  function panelTitle() {
    return "System Info" + (appVersion ? "  v" + appVersion : "")
  }

  function detailTitle() {
    if (infoKey === "globalCpu") return strings.t("cpu") + " · " + strings.t("details")
    if (infoKey === "globalGpu") return strings.t("gpu") + " · " + strings.t("details")
    if (infoKey === "globalDisk") return strings.t("disk") + " · " + strings.t("details")
    if (infoKey === "globalMem") return strings.t("memory") + " · " + strings.t("details")
    if (infoKey === "globalNet") return strings.t("network") + " · " + strings.t("details")
    if (infoKey === "globalRes") return strings.t("resolution") + " · " + strings.t("details")
    if (infoKey === "focusName") return strings.t("showName") + " · " + strings.t("details")
    if (infoKey === "focusPid") return "PID · " + strings.t("details")
    if (infoKey === "focusCpu") return strings.t("cpu") + " · " + strings.t("details")
    if (infoKey === "focusGpu") return strings.t("gpu") + " · " + strings.t("details")
    if (infoKey === "focusNet") return strings.t("network") + " · " + strings.t("details")
    if (infoKey === "focusFps") return "FPS · " + strings.t("details")
    return ""
  }

  function detailText() {
    var lines = []
    if (infoKey === "globalCpu") {
      lines.push("system " + fmt(cpu.system_percent, 1) + "%  " + fmt(cpu.temperature_c, 0) + "°C ("
        + String(cpu.temperature_label || "package") + ")  "
        + fmt(cpu.frequency_mhz, 0) + " MHz  " + fmt(cpu.cores, 0) + " cores")
      if (cpu.load) lines.push("load " + cpu.load.join(" / "))
      lines.push("focus " + coreCountText(focusCpuValue) + "/" + fmt(cpu.cores, 0)
        + " cores  " + fmt(focusCpuPercent, 1) + "%  ("
        + fmt(focusCpuValue, 1) + "% core sum)  RSS " + bytesShort(proc.rss_bytes)
        + "  threads " + fmt(proc.threads, 0))
      if (root.corePercentText()) {
        lines.push("system cores:")
        lines.push(root.corePercentText())
      }
    } else if (infoKey === "globalGpu") {
      var adapters = gpu.adapters || []
      for (var i = 0; i < adapters.length; i++) {
        var a = adapters[i]
        lines.push(String(a.name) + "  " + fmt(a.system_percent, 1) + "%  "
          + fmt(a.temperature_c, 0) + "°C  " + fmt(a.frequency_mhz, 0) + " MHz")
      }
      lines.push("focus " + fmt(focusGpuValue, 1) + "%  VRAM " + bytesShort(gpu.memory_process_bytes))
      if (isNum(gpu.power_w)) lines.push("power " + fmt(gpu.power_w, 1) + " W")
    } else if (infoKey === "globalDisk") {
      lines.push("R " + rateShort(disk.system_read_bps) + "  W " + rateShort(disk.system_write_bps)
        + "  busy " + fmt(disk.busy_percent, 1) + "%  " + fmt(disk.temperature_c, 0) + "°C")
      var devices = disk.devices || []
      for (var d = 0; d < devices.length; d++)
        lines.push(String(devices[d].name) + "  " + fmt(devices[d].temperature_c, 0) + "°C  " + String(devices[d].model || ""))
      var paths = disk.paths || []
      for (var q = 0; q < paths.length; q++)
        lines.push(String(paths[q].path) + "  " + fmt(paths[q].used_percent, 1) + "% used  " + bytesShort(paths[q].free_bytes) + " free")
    } else if (infoKey === "globalMem") {
      lines.push(bytesShort(mem.system_used_bytes) + " / " + bytesShort(mem.system_total_bytes)
        + "  " + fmt(mem.system_percent, 1) + "%")
      lines.push("swap " + bytesShort(mem.swap_used_bytes) + " / " + bytesShort(mem.swap_total_bytes))
      lines.push("focus " + bytesShort(mem.process_bytes) + "  " + fmt(mem.process_percent, 1) + "%")
    } else if (infoKey === "globalNet") {
      lines.push("system ↓ " + rateShort(net.rx_bps) + "  ↑ " + rateShort(net.tx_bps))
      var interfaces = net.interfaces || []
      for (var n = 0; n < interfaces.length; n++)
        lines.push(String(interfaces[n].name) + "  ↓ " + rateShort(interfaces[n].rx_bps) + "  ↑ " + rateShort(interfaces[n].tx_bps))
      lines.push("focus TCP ↓ " + rateShort(netProcess.rx_bps) + "  ↑ " + rateShort(netProcess.tx_bps)
        + "  sockets " + fmt(netProcess.sockets, 0))
      if (root.networkProcessList()) lines.push("network processes " + root.networkProcessList())
    } else if (infoKey === "globalRes") {
      lines.push(disp ? String(disp.width) + "×" + String(disp.height) + " @ " + fmt(disp.refresh_hz, 0) + " Hz" : "—")
      lines.push("monitor " + String(disp ? (disp.name || "—") : "—") + "  scale " + fmt(disp ? disp.scale : null, 2))
    } else if (infoKey === "focusName") {
      lines.push("window " + String(win ? (win.title || "—") : "—"))
      lines.push("class " + String(win ? (win.class || "—") : "—") + "  process " + String(proc.name || "—"))
      if (proc.cmdline) lines.push("cmd " + shortName(String(proc.cmdline)))
    } else if (infoKey === "focusPid") {
      lines.push("pid " + String(win ? (win.pid || "—") : "—") + "  threads " + fmt(proc.threads, 0))
      lines.push("tree " + fmt(proc.pids_total, 0) + " pids  " + (proc.pids ? proc.pids.join(", ") : "—"))
    } else if (infoKey === "focusCpu") {
      lines.push("focus " + coreCountText(focusCpuValue) + "/" + fmt(cpu.cores, 0)
        + " cores  " + fmt(focusCpuPercent, 1) + "%  ("
        + fmt(focusCpuValue, 1) + "% core sum)  " + fmt(cpu.temperature_c, 0) + "°C ("
        + String(cpu.temperature_label || "package") + ")"
        + "  RSS " + bytesShort(proc.rss_bytes) + "  threads " + fmt(proc.threads, 0))
      if (root.corePercentText()) {
        lines.push("system cores:")
        lines.push(root.corePercentText())
      }
      lines.push("device temperature is shared, not process-attributed")
    } else if (infoKey === "focusGpu") {
      lines.push("focus " + fmt(focusGpuValue, 1) + "% / global " + fmt(globalGpuPercent, 1) + "%"
        + "  VRAM " + bytesShort(gpu.memory_process_bytes))
      lines.push(String(gpu.name || "—"))
    } else if (infoKey === "focusNet") {
      if (netProcess.available !== true) {
        lines.push("ss unavailable")
      } else {
        lines.push("TCP ↓ " + rateShort(netProcess.rx_bps) + "  ↑ " + rateShort(netProcess.tx_bps)
          + "  sockets " + fmt(netProcess.sockets, 0))
        if (root.networkProcessList()) lines.push("network processes " + root.networkProcessList())
        lines.push("process TCP only · source ss · UDP is not counted")
      }
    } else if (infoKey === "focusFps") {
      if (hasFps) {
        lines.push(fmt(fpsValue, 1) + " FPS  frame " + fmt(fps.frametime_ms, 2) + " ms")
        lines.push("source " + String(fps.source || "—") + "  api " + String(fps.api || "—")
          + "  pid " + String(fps.pid || "—") + "  frames " + fmt(fps.frames, 0))
        var hist = fps.history || []
        if (hist.length) {
          var sum = 0
          for (var h = 0; h < hist.length; h++) sum += Number(hist[h])
          lines.push("history avg " + fmt(sum / hist.length, 1) + " FPS")
        }
      } else {
        lines.push(strings.t("fpsLaunchHint"))
      }
    }
    return lines.join("\n")
  }

  function settingsRows() {
    var rows = []
    var on = strings.t("onLabel")
    var off = strings.t("offLabel")
    function onOff(value) { return value ? on : off }
    function add(label, state, left, right, activate) {
      rows.push({ label: label, state: state, left: left, right: right, activate: activate })
    }
    function focusToggle(flag) {
      return function() { root.setFlag("focus", flag, !root.showFocusFlag(flag)) }
    }
    function globalToggle(flag, value) {
      return function() { root.setFlag("global", flag, !value()) }
    }

    add(strings.t("mergeRows"), onOff(root.merged),
      function() { root.setMerged(false) },
      function() { root.setMerged(true) },
      function() { root.setMerged(!root.merged) })
    if (root.merged) {
      add(strings.t("mergedView"), root.mergedOrder === "focusTop" ? strings.t("focusTop") : strings.t("globalTop"),
        function() { root.setMergedOrder("globalTop") },
        function() { root.setMergedOrder("focusTop") },
        function() { root.setMergedOrder(root.mergedOrder === "focusTop" ? "globalTop" : "focusTop") })
    }

    add(strings.t("focusRow") + " · " + strings.t("showFocusRow"), onOff(root.showFocusRow),
      function() { root.setFlag("focus", "rowVisible", false) },
      function() { root.setFlag("focus", "rowVisible", true) },
      function() { root.setFlag("focus", "rowVisible", !root.showFocusRow) })
    add(strings.t("focusRow") + " · " + strings.t("showName"), onOff(root.showFocusFlag("showName")),
      function() { root.setFlag("focus", "showName", false) },
      function() { root.setFlag("focus", "showName", true) }, focusToggle("showName"))
    add(strings.t("focusRow") + " · PID", onOff(root.showFocusFlag("showPid")),
      function() { root.setFlag("focus", "showPid", false) },
      function() { root.setFlag("focus", "showPid", true) }, focusToggle("showPid"))
    add(strings.t("focusRow") + " · " + strings.t("showCpu"), onOff(root.showFocusFlag("showCpu")),
      function() { root.setFlag("focus", "showCpu", false) },
      function() { root.setFlag("focus", "showCpu", true) }, focusToggle("showCpu"))
    add(strings.t("focusRow") + " · " + strings.t("showGpu"), onOff(root.showFocusFlag("showGpu")),
      function() { root.setFlag("focus", "showGpu", false) },
      function() { root.setFlag("focus", "showGpu", true) }, focusToggle("showGpu"))
    add(strings.t("focusRow") + " · " + strings.t("showNet"), onOff(root.showFocusFlag("showNet")),
      function() { root.setFlag("focus", "showNet", false) },
      function() { root.setFlag("focus", "showNet", true) }, focusToggle("showNet"))
    add(strings.t("focusRow") + " · " + strings.t("showFps"), onOff(root.showFocusFlag("showFps")),
      function() { root.setFlag("focus", "showFps", false) },
      function() { root.setFlag("focus", "showFps", true) }, focusToggle("showFps"))

    if (!root.merged) {
      add(strings.t("focusRow") + " · " + strings.t("gap"), String(root.rowGap("focus")),
        function() { root.setRowNumber("focus", "gap", Math.max(0, root.rowGap("focus") - 2)) },
        function() { root.setRowNumber("focus", "gap", Math.min(24, root.rowGap("focus") + 2)) },
        function() { root.setRowNumber("focus", "gap", Math.min(24, root.rowGap("focus") + 2)) })
      add(strings.t("focusRow") + " · " + strings.t("fontSize"), String(root.rowFont("focus")),
        function() { root.setRowNumber("focus", "fontSize", Math.max(9, root.rowFont("focus") - 1)) },
        function() { root.setRowNumber("focus", "fontSize", Math.min(16, root.rowFont("focus") + 1)) },
        function() { root.setRowNumber("focus", "fontSize", Math.min(16, root.rowFont("focus") + 1)) })
      add(strings.t("focusRow") + " · " + strings.t("refresh"), String(root.rowRefresh("focus")) + " ms",
        function() { root.setRowNumber("focus", "refreshMs", root.previousRefresh(root.rowRefresh("focus"))) },
        function() { root.setRowNumber("focus", "refreshMs", root.nextRefresh(root.rowRefresh("focus"))) },
        function() { root.setRowNumber("focus", "refreshMs", root.nextRefresh(root.rowRefresh("focus"))) })
    }

    add(strings.t("globalRow") + " · " + strings.t("showGlobalRow"), onOff(root.showGlobalRow),
      function() { root.setFlag("global", "rowVisible", false) },
      function() { root.setFlag("global", "rowVisible", true) },
      function() { root.setFlag("global", "rowVisible", !root.showGlobalRow) })
    add(strings.t("globalRow") + " · " + strings.t("showCpu"), onOff(root.showCpu),
      function() { root.setFlag("global", "showCpu", false) },
      function() { root.setFlag("global", "showCpu", true) }, globalToggle("showCpu", function() { return root.showCpu }))
    add(strings.t("globalRow") + " · " + strings.t("showGpu"), onOff(root.showGpu),
      function() { root.setFlag("global", "showGpu", false) },
      function() { root.setFlag("global", "showGpu", true) }, globalToggle("showGpu", function() { return root.showGpu }))
    add(strings.t("globalRow") + " · " + strings.t("showDisk"), onOff(root.showDisk),
      function() { root.setFlag("global", "showDisk", false) },
      function() { root.setFlag("global", "showDisk", true) }, globalToggle("showDisk", function() { return root.showDisk }))
    add(strings.t("globalRow") + " · " + strings.t("showMem"), onOff(root.showMem),
      function() { root.setFlag("global", "showMem", false) },
      function() { root.setFlag("global", "showMem", true) }, globalToggle("showMem", function() { return root.showMem }))
    add(strings.t("globalRow") + " · " + strings.t("showNet"), onOff(root.showNet),
      function() { root.setFlag("global", "showNet", false) },
      function() { root.setFlag("global", "showNet", true) }, globalToggle("showNet", function() { return root.showNet }))
    add(strings.t("globalRow") + " · " + strings.t("showRes"), onOff(root.showRes),
      function() { root.setFlag("global", "showRes", false) },
      function() { root.setFlag("global", "showRes", true) }, globalToggle("showRes", function() { return root.showRes }))

    if (!root.merged) {
      add(strings.t("globalRow") + " · " + strings.t("gap"), String(root.rowGap("global")),
        function() { root.setRowNumber("global", "gap", Math.max(0, root.rowGap("global") - 2)) },
        function() { root.setRowNumber("global", "gap", Math.min(24, root.rowGap("global") + 2)) },
        function() { root.setRowNumber("global", "gap", Math.min(24, root.rowGap("global") + 2)) })
      add(strings.t("globalRow") + " · " + strings.t("fontSize"), String(root.rowFont("global")),
        function() { root.setRowNumber("global", "fontSize", Math.max(9, root.rowFont("global") - 1)) },
        function() { root.setRowNumber("global", "fontSize", Math.min(16, root.rowFont("global") + 1)) },
        function() { root.setRowNumber("global", "fontSize", Math.min(16, root.rowFont("global") + 1)) })
      add(strings.t("globalRow") + " · " + strings.t("refresh"), String(root.rowRefresh("global")) + " ms",
        function() { root.setRowNumber("global", "refreshMs", root.previousRefresh(root.rowRefresh("global"))) },
        function() { root.setRowNumber("global", "refreshMs", root.nextRefresh(root.rowRefresh("global"))) },
        function() { root.setRowNumber("global", "refreshMs", root.nextRefresh(root.rowRefresh("global"))) })
    } else {
      add(strings.t("mergedView") + " · " + strings.t("gap"), String(root.rowGap("global")),
        function() { root.setSharedNumber("gap", Math.max(0, root.rowGap("global") - 2)) },
        function() { root.setSharedNumber("gap", Math.min(24, root.rowGap("global") + 2)) },
        function() { root.setSharedNumber("gap", Math.min(24, root.rowGap("global") + 2)) })
      add(strings.t("mergedView") + " · " + strings.t("fontSize"), String(root.rowFont("global")),
        function() { root.setSharedNumber("fontSize", Math.max(9, root.rowFont("global") - 1)) },
        function() { root.setSharedNumber("fontSize", Math.min(16, root.rowFont("global") + 1)) },
        function() { root.setSharedNumber("fontSize", Math.min(16, root.rowFont("global") + 1)) })
      add(strings.t("mergedView") + " · " + strings.t("refresh"), String(root.rowRefresh("global")) + " ms",
        function() { root.setSharedNumber("refreshMs", root.previousRefresh(root.rowRefresh("global"))) },
        function() { root.setSharedNumber("refreshMs", root.nextRefresh(root.rowRefresh("global"))) },
        function() { root.setSharedNumber("refreshMs", root.nextRefresh(root.rowRefresh("global"))) })
    }

    add(strings.t("dock") + " · " + strings.t("globalRow"), root.dockGlobal === "left" ? strings.t("left") : strings.t("right"),
      function() { root.moveDock("seedcm.system-info-global", "left") },
      function() { root.moveDock("seedcm.system-info-global", "right") },
      function() { root.moveDock("seedcm.system-info-global", root.dockGlobal === "left" ? "right" : "left") })
    add(strings.t("dock") + " · " + strings.t("focusRow"), root.dockFocus === "left" ? strings.t("left") : strings.t("right"),
      function() { root.moveDock("seedcm.system-info", "left") },
      function() { root.moveDock("seedcm.system-info", "right") },
      function() { root.moveDock("seedcm.system-info", root.dockFocus === "left" ? "right" : "left") })
    return rows
  }

  function settingsMove(delta) {
    var rows = root.settingsRows()
    if (!rows.length) return
    root.settingsSelection = Math.max(0, Math.min(rows.length - 1, root.settingsSelection + delta))
  }

  function settingsAdjust(delta) {
    var rows = root.settingsRows()
    if (!rows.length) return
    root.settingsSelection = Math.max(0, Math.min(rows.length - 1, root.settingsSelection))
    var row = rows[root.settingsSelection]
    if (!row) return
    if (delta < 0) row.left()
    else row.right()
  }

  function settingsActivate() {
    var rows = root.settingsRows()
    if (!rows.length) return
    root.settingsSelection = Math.max(0, Math.min(rows.length - 1, root.settingsSelection))
    var row = rows[root.settingsSelection]
    if (row && row.activate) row.activate()
  }

  function settingsLabel() {
    var rows = root.settingsRows()
    if (!rows.length) return ""
    root.settingsSelection = Math.max(0, Math.min(rows.length - 1, root.settingsSelection))
    var row = rows[root.settingsSelection]
    return row.label + "：" + row.state
  }

  function enterSettingsMode() {
    if (root.bar)
      root.bar.run("hyprctl dispatch 'hl.dsp.submap(\"fps-settings\")'")
  }

  function leaveSettingsMode() {
    if (root.bar)
      root.bar.run("hyprctl dispatch 'hl.dsp.submap(\"reset\")'")
  }

  function openSettings() {
    settingsOpen = true
    infoOpen = false
    settingsSelection = 0
    enterSettingsMode()
  }

  function enterShortcutMode() {
    if (root.bar)
      root.bar.run("hyprctl dispatch 'hl.dsp.submap(\"fps-panel\")'")
  }

  function leaveShortcutMode() {
    if (root.bar)
      root.bar.run("hyprctl dispatch 'hl.dsp.submap(\"reset\")'")
  }

  function openShortcutHelp() {
    settingsOpen = false
    panelColumn = 0
    panelFocusIndex = 0
    panelGlobalIndex = 0
    panelViewIndex = 0
    panelEditing = false
    shortcutHelpOpen = true
    enterShortcutMode()
  }

  function exitShortcutHelp() {
    shortcutHelpOpen = false
    panelEditing = false
    leaveShortcutMode()
  }

  function activateShortcut(action) {
    shortcutHelpOpen = false
    Qt.callLater(action)
  }

  function shortcutDigit(event) {
    var text = String(event.text || "")
    if (text.length === 1 && "1234567890".indexOf(text) >= 0)
      return parseInt(text, 10)
    if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
      return event.key - Qt.Key_0
    var shifted = { 0x21: 1, 0x40: 2, 0x23: 3, 0x24: 4, 0x25: 5, 0x5e: 6 }
    return shifted[event.key] || 0
  }


    onVisibleChanged: {
      if (visible) Qt.callLater(function() { popupKeyItem.forceActiveFocus() })
    }

  function closeAll() {
    infoOpen = false
    settingsOpen = false
    shortcutHelpOpen = false
    leaveSettingsMode()
    leaveShortcutMode()
  }

  function close() {
    closeAll()
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  ShellIpc {
    target: "seedcm.system-info-global"
    function openInfo(): void { root.openInfo("") }
    function openSettings(): void { root.openSettings() }
    function openShortcutHelp(): void { root.openShortcutHelp() }
    function shortcutUp(): void { root.shortcutMove(-1) }
    function shortcutDown(): void { root.shortcutMove(1) }
    function shortcutLeft(): void { root.shortcutAdjust(-1) }
    function shortcutRight(): void { root.shortcutAdjust(1) }
    function shortcutEnter(): void { root.panelConfirm() }
    function shortcutEscape(): void { root.panelEscape() }
    function shortcutColumnNext(): void { root.panelSwitch(1) }
    function shortcutColumnPrev(): void { root.panelSwitch(-1) }
    function shortcutClose(): void { root.exitShortcutHelp() }
    function focus1(): void { root.runPanelKey(0, "1") }
    function focus2(): void { root.runPanelKey(0, "2") }
    function focus3(): void { root.runPanelKey(0, "3") }
    function focus4(): void { root.runPanelKey(0, "4") }
    function focus5(): void { root.runPanelKey(0, "5") }
    function focus6(): void { root.runPanelKey(0, "6") }
    function focus7(): void { root.runPanelKey(0, "7") }
    function focusGap(): void { root.runPanelKey(0, "G") }
    function focusFont(): void { root.runPanelKey(0, "F") }
    function focusRefresh(): void { root.runPanelKey(0, "R") }
    function focusDock(): void { root.runPanelKey(0, "D") }
    function global1(): void { root.runPanelKey(1, "1") }
    function global2(): void { root.runPanelKey(1, "2") }
    function global3(): void { root.runPanelKey(1, "3") }
    function global4(): void { root.runPanelKey(1, "4") }
    function global5(): void { root.runPanelKey(1, "5") }
    function global6(): void { root.runPanelKey(1, "6") }
    function global7(): void { root.runPanelKey(1, "7") }
    function global8(): void { root.runPanelKey(1, "8") }
    function global9(): void { root.runPanelKey(1, "9") }
    function globalGap(): void { root.runPanelKey(1, "G") }
    function globalFont(): void { root.runPanelKey(1, "F") }
    function globalRefresh(): void { root.runPanelKey(1, "R") }
    function globalDock(): void { root.runPanelKey(1, "D") }
    function view1(): void { root.runPanelKey(2, "1") }
    function view2(): void { root.runPanelKey(2, "2") }
    function view3(): void { root.runPanelKey(2, "3") }
    function view4(): void { root.runPanelKey(2, "4") }
    function view5(): void { root.runPanelKey(2, "5") }
    function view6(): void { root.runPanelKey(2, "6") }
    function view7(): void { root.runPanelKey(2, "7") }
    function viewA(): void { root.runPanelKey(2, "A") }
    function viewB(): void { root.runPanelKey(2, "B") }
    function viewC(): void { root.runPanelKey(2, "C") }
    function viewD(): void { root.runPanelKey(2, "D") }
    function viewE(): void { root.runPanelKey(2, "E") }
    function viewF(): void { root.runPanelKey(2, "F") }
    function settingsUp(): void { root.settingsMove(-1) }
    function settingsDown(): void { root.settingsMove(1) }
    function settingsLeft(): void { root.settingsAdjust(-1) }
    function settingsRight(): void { root.settingsAdjust(1) }
    function settingsEnter(): void { root.settingsActivate() }
    function closeShortcutHelp(): void { root.shortcutHelpOpen = false }
    function exitShortcutHelp(): void { root.exitShortcutHelp() }
    function close(): void { root.close() }
    function closeAll(): void { root.closeAll() }
    function refresh(): void { stateFile.reload() }

    function openGlobalCpu(): void { root.openInfo("globalCpu") }
    function openGlobalGpu(): void { root.openInfo("globalGpu") }
    function openGlobalDisk(): void { root.openInfo("globalDisk") }
    function openGlobalMem(): void { root.openInfo("globalMem") }
    function openGlobalNet(): void { root.openInfo("globalNet") }
    function openGlobalRes(): void { root.openInfo("globalRes") }
    function openFocusName(): void { root.openInfo("focusName") }
    function openFocusPid(): void { root.openInfo("focusPid") }
    function openFocusCpu(): void { root.openInfo("focusCpu") }
    function openFocusGpu(): void { root.openInfo("focusGpu") }
    function openFocusNet(): void { root.openInfo("focusNet") }
    function openFocusFps(): void { root.openInfo("focusFps") }

    function toggleMerge(): void { root.setMerged(!root.merged) }
    function toggleOrder(): void { root.setMergedOrder(root.mergedOrder === "focusTop" ? "globalTop" : "focusTop") }
    function toggleFocusRow(): void { root.setFlag("focus", "rowVisible", !root.showFocusRow) }
    function toggleGlobalRow(): void { root.setFlag("global", "rowVisible", !root.showGlobalRow) }

    function toggleFocusName(): void { root.setFlag("focus", "showName", !root.showFocusFlag("showName")) }
    function toggleFocusPid(): void { root.setFlag("focus", "showPid", !root.showFocusFlag("showPid")) }
    function toggleFocusCpu(): void { root.setFlag("focus", "showCpu", !root.showFocusFlag("showCpu")) }
    function toggleFocusGpu(): void { root.setFlag("focus", "showGpu", !root.showFocusFlag("showGpu")) }
    function toggleFocusNet(): void { root.setFlag("focus", "showNet", !root.showFocusFlag("showNet")) }
    function toggleFocusFps(): void { root.setFlag("focus", "showFps", !root.showFocusFlag("showFps")) }

    function toggleGlobalCpu(): void { root.setFlag("global", "showCpu", !root.showCpu) }
    function toggleGlobalGpu(): void { root.setFlag("global", "showGpu", !root.showGpu) }
    function toggleGlobalDisk(): void { root.setFlag("global", "showDisk", !root.showDisk) }
    function toggleGlobalMem(): void { root.setFlag("global", "showMem", !root.showMem) }
    function toggleGlobalNet(): void { root.setFlag("global", "showNet", !root.showNet) }
    function toggleGlobalRes(): void { root.setFlag("global", "showRes", !root.showRes) }
  }

  FileView {
    id: shellFile
    path: root.shellPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.parseShell(text())
    onFileChanged: reload()
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: false
    printErrors: false
    onLoaded: root.applyState(text())
    onLoadFailed: root.applyState("")
  }

  Timer {
    interval: root.refreshMs
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      root.clockNow = Date.now()
      stateFile.reload()
      shellFile.reload()
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) root.openShortcutHelp()
      else root.openInfo("")
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipText())
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  Row {
    id: metrics
    anchors.centerIn: parent
    visible: !root.merged && root.rowVisible
    spacing: root.gapPx

    BarMetric { metricKey: "globalCpu"; text: root.globalCpuText(); warning: root.warnGlobalCpu; visible: root.showCpu; fixedWidth: Math.round(80 * root.fontScale); foreground: root.uiFg; fontSize: root.metricFont }
    BarMetric { metricKey: "globalGpu"; text: root.globalGpuText(); warning: root.warnGlobalGpu; visible: root.showGpu; fixedWidth: Math.round(80 * root.fontScale); foreground: root.uiFg; fontSize: root.metricFont }
    BarMetric { metricKey: "globalDisk"; text: root.globalDiskText(); warning: root.warnGlobalDisk; visible: root.showDisk; fixedWidth: Math.round(139 * root.fontScale); foreground: root.uiFg; fontSize: root.metricFont }
    BarMetric { metricKey: "globalMem"; text: root.globalMemText(); warning: root.warnGlobalMem; visible: root.showMem; fixedWidth: Math.round(116 * root.fontScale); foreground: root.uiFg; fontSize: root.metricFont }
    BarMetric { metricKey: "globalNet"; text: root.globalNetText(); warning: root.warnGlobalNet; visible: root.showNet; fixedWidth: Math.round(147 * root.fontScale); foreground: root.uiFg; fontSize: root.metricFont }
    BarMetric { metricKey: "globalRes"; text: root.globalResText(); visible: root.showRes; fixedWidth: Math.round(131 * root.fontScale); foreground: root.uiFg; fontSize: root.metricFont }
  }

  Item {
    id: mergedStack
    anchors.centerIn: parent
    visible: root.merged && root.mergedVisible
    width: Math.max(mergedGlobalRow.implicitWidth, mergedFocusRow.implicitWidth)
    height: root.mergedRowHeight * root.mergedRows

    Row {
      id: mergedGlobalRow
      y: root.mergedGlobalY
      visible: root.rowVisible
      height: root.mergedRowHeight
      spacing: root.rowGap("global")

      BarMetric { metricKey: "globalCpu"; text: root.globalCpuText(); warning: root.warnGlobalCpu; visible: root.showCpu; fixedWidth: Math.round(80 * root.mergedGlobalScale); foreground: root.uiFg; fontSize: root.mergedGlobalFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "globalGpu"; text: root.globalGpuText(); warning: root.warnGlobalGpu; visible: root.showGpu; fixedWidth: Math.round(80 * root.mergedGlobalScale); foreground: root.uiFg; fontSize: root.mergedGlobalFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "globalDisk"; text: root.globalDiskText(); warning: root.warnGlobalDisk; visible: root.showDisk; fixedWidth: Math.round(139 * root.mergedGlobalScale); foreground: root.uiFg; fontSize: root.mergedGlobalFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "globalMem"; text: root.globalMemText(); warning: root.warnGlobalMem; visible: root.showMem; fixedWidth: Math.round(116 * root.mergedGlobalScale); foreground: root.uiFg; fontSize: root.mergedGlobalFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "globalNet"; text: root.globalNetText(); warning: root.warnGlobalNet; visible: root.showNet; fixedWidth: Math.round(147 * root.mergedGlobalScale); foreground: root.uiFg; fontSize: root.mergedGlobalFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "globalRes"; text: root.globalResText(); visible: root.showRes; fixedWidth: Math.round(131 * root.mergedGlobalScale); foreground: root.uiFg; fontSize: root.mergedGlobalFont; rowHeight: root.mergedRowHeight }
    }

    Row {
      id: mergedFocusRow
      y: root.mergedFocusY
      visible: root.focusRowVisible
      height: root.mergedRowHeight
      spacing: root.rowGap("focus")

      BarMetric { metricKey: "focusName"; text: root.focusProcNameText(); bold: true; visible: root.showFocusName; fixedWidth: Math.round(131 * root.mergedFocusScale); foreground: root.uiFg; fontSize: root.mergedFocusFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "focusPid"; text: root.focusPidText(); visible: root.showFocusPid; fixedWidth: Math.round(72 * root.mergedFocusScale); foreground: root.uiFg; fontSize: root.mergedFocusFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "focusCpu"; text: root.focusCpuText(); warning: root.warnFocusCpu; visible: root.showFocusCpu; fixedWidth: Math.round(155 * root.mergedFocusScale); foreground: root.uiFg; fontSize: root.mergedFocusFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "focusGpu"; text: root.focusGpuText(); warning: root.warnFocusGpu; visible: root.showFocusGpu; fixedWidth: Math.round(125 * root.mergedFocusScale); foreground: root.uiFg; fontSize: root.mergedFocusFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "focusNet"; text: root.focusNetText(); warning: root.warnFocusNet; visible: root.showFocusNet; fixedWidth: Math.round(147 * root.mergedFocusScale); foreground: root.uiFg; fontSize: root.mergedFocusFont; rowHeight: root.mergedRowHeight }
      BarMetric { metricKey: "focusFps"; text: root.focusFpsText(); warning: root.warnFocusFps; visible: root.showFocusFps; fixedWidth: Math.round(47 * root.mergedFocusScale); foreground: Commons.Color.accent; fontSize: root.mergedFocusFont; rowHeight: root.mergedRowHeight }
    }
  }


  Process {
    id: cursorProcess
    command: ["hyprctl", "cursorpos"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parts = String(text).trim().split(",")
        if (parts.length >= 2) {
          root.infoX = Number(parts[0].trim()) || 0
          root.infoY = Number(parts[1].trim()) || 0
        }
      }
    }
  }

  PanelWindow {
    id: infoOverlay
    visible: root.infoOpen
    screen: root.QsWindow.window ? root.QsWindow.window.screen : null
    color: "transparent"
    WlrLayershell.namespace: "system-info-cursor-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true; right: true; bottom: true }

    MouseArea {
      anchors.fill: parent
      onClicked: root.closeAll()
    }

    Rectangle {
      id: infoCard
      width: Math.min(Style.space(440), parent.width - Style.space(24))
      height: infoColumn.implicitHeight + Style.space(24)
      x: Math.max(Style.space(12), Math.min(root.infoX - width / 2, parent.width - width - Style.space(12)))
      y: {
        var below = root.infoY + Style.space(16)
        if (below + height > parent.height - Style.space(12))
          below = root.infoY - height - Style.space(16)
        return Math.max(Style.space(12), Math.min(below, parent.height - height - Style.space(12)))
      }
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      border.color: Commons.Color.popups.border
      border.width: Math.max(1, Style.space(2))

      MouseArea { anchors.fill: parent }

  Column {
        id: infoColumn
        x: Style.space(12)
        y: Style.space(12)
        width: parent.width - Style.space(24)
        spacing: Style.space(7)

        Text {
          textFormat: Text.PlainText
          text: strings.t("overview")
          color: root.uiFg
          font.family: root.uiFont
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        InfoLine {
          label: strings.t("cpu")
          value: root.fmt(cpu.system_percent, 1) + "%  " + root.fmt(cpu.temperature_c, 0) + "°C"
            + "  " + root.fmt(cpu.frequency_max_mhz, 0) + " MHz"
        }
        InfoLine {
          label: strings.t("gpu")
          value: root.fmt(root.globalGpuPercent, 1) + "%  " + root.fmt(root.globalGpuTemp, 0) + "°C"
        }
        InfoLine {
          label: strings.t("disk")
          value: "R " + root.rateShort(disk.system_read_bps) + "  W " + root.rateShort(disk.system_write_bps)
            + "  " + root.fmt(disk.busy_percent, 0) + "%  " + root.fmt(disk.temperature_c, 0) + "°C"
        }
        InfoLine {
          label: strings.t("memory")
          value: root.bytesShort(mem.system_used_bytes) + " / " + root.bytesShort(mem.system_total_bytes)
            + "  " + root.fmt(mem.system_percent, 0) + "%"
        }
        InfoLine {
          label: strings.t("network")
          value: "↓ " + root.rateShort(net.rx_bps) + "   ↑ " + root.rateShort(net.tx_bps)
        }
        InfoLine {
          label: strings.t("resolution")
          value: disp ? String(disp.width) + "×" + String(disp.height) + " @ " + root.fmt(disp.refresh_hz, 0) + " Hz" : "—"
        }

        Rectangle {
          visible: root.infoKey !== ""
        width: parent.width - Style.space(24)
          implicitHeight: detailColumn.implicitHeight + Style.space(16)
          radius: Style.space(4)
          color: Qt.rgba(0.11, 0.12, 0.15, 0.96)
          border.color: Commons.Color.accent
          border.width: 1

          Column {
            id: detailColumn
            width: parent.width - Style.space(16)
            anchors.centerIn: parent
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
        width: parent.width - Style.space(24)
              text: root.detailTitle()
              color: Commons.Color.accent
              font.family: root.uiFont
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
        width: parent.width - Style.space(24)
              text: root.detailText()
              wrapMode: Text.WordWrap
              color: root.uiFg
              font.family: root.uiFont
              font.pixelSize: Style.font.bodySmall
            }
          }
        }

        Text {
          textFormat: Text.PlainText
        width: parent.width - Style.space(24)
          text: strings.t("shortcutHint")
          wrapMode: Text.WordWrap
          color: Qt.darker(root.uiFg, 1.7)
          font.family: root.uiFont
          font.pixelSize: Style.font.caption
        }

        Text {
          textFormat: Text.PlainText
        width: parent.width - Style.space(24)
          text: strings.t("closeHint")
          color: Qt.darker(root.uiFg, 1.7)
          font.family: root.uiFont
          font.pixelSize: Style.font.caption
        }
      }
    }
  }


  PopupCard {
    id: settingsCard
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.settingsOpen
    margin: Style.space(12)
    contentWidth: settingsCard.fittedContentWidth(Style.space(520))
    contentHeight: settingsCard.fittedContentHeight(settingsColumn.implicitHeight + Style.space(12))

    Column {
      id: settingsColumn
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: strings.t("settings")
        color: root.uiFg
        font.family: root.uiFont
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Rectangle {
        width: parent.width
        height: Style.space(28)
        radius: Style.space(4)
        color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.12)
        border.color: Commons.Color.accent
        border.width: 1

        Text {
          anchors.fill: parent
          anchors.leftMargin: Style.space(8)
          anchors.rightMargin: Style.space(8)
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: "▶ " + root.settingsLabel() + "   " + strings.t("keyboardHint")
          elide: Text.ElideRight
          color: root.uiFg
          font.family: root.uiFont
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }

      Repeater {
        model: root.settingsRows()
        delegate: SettingsLine {
          label: modelData.label
          state: modelData.state
          selected: index === root.settingsSelection
          onActivated: {
            root.settingsSelection = index
            root.settingsActivate()
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: strings.t("shortcutHint")
        wrapMode: Text.WordWrap
        color: Qt.darker(root.uiFg, 1.7)
        font.family: root.uiFont
        font.pixelSize: Style.font.caption
      }
    }
  }

  PanelWindow {
    id: shortcutOverlay
    visible: root.shortcutHelpOpen
    screen: root.QsWindow.window ? root.QsWindow.window.screen : null
    color: "transparent"
    WlrLayershell.namespace: "system-fps-shortcuts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.shortcutHelpOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      left: true
      right: true
      bottom: true
    }

    onVisibleChanged: {
      if (visible) Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true

      Keys.onPressed: function(event) {
        var mods = event.modifiers
        var digit = root.shortcutDigit(event)

        if (mods === Qt.NoModifier) {
          if (event.key === Qt.Key_C) {
            event.accepted = true
            root.exitShortcutHelp()
            return
          }
          if (event.key === Qt.Key_O) {
            event.accepted = true
            root.activateShortcut(function() { root.openInfo("") })
            return
          }
          if (event.key === Qt.Key_M) {
            event.accepted = true
            root.shortcutHelpOpen = false
            root.setMerged(!root.merged)
            return
          }
          if (event.key === Qt.Key_T) {
            event.accepted = true
            root.shortcutHelpOpen = false
            root.setMergedOrder(root.mergedOrder === "focusTop" ? "globalTop" : "focusTop")
            return
          }
          if (event.key === Qt.Key_J) {
            event.accepted = true
            root.shortcutHelpOpen = false
            root.setFlag("focus", "rowVisible", !root.showFocusRow)
            return
          }
          if (event.key === Qt.Key_K) {
            event.accepted = true
            root.shortcutHelpOpen = false
            root.setFlag("global", "rowVisible", !root.showGlobalRow)
            return
          }
          if (digit >= 1 && digit <= 6) {
            event.accepted = true
            var globalKeys = ["globalCpu", "globalGpu", "globalDisk", "globalMem", "globalNet", "globalRes"]
            var globalKey = globalKeys[digit - 1]
            root.activateShortcut(function() { root.openInfo(globalKey) })
            return
          }
        }

        if (mods === Qt.ShiftModifier && digit >= 1 && digit <= 6) {
          event.accepted = true
          var focusKeys = ["focusName", "focusPid", "focusCpu", "focusGpu", "focusNet", "focusFps"]
          var focusKey = focusKeys[digit - 1]
          root.activateShortcut(function() { root.openInfo(focusKey) })
          return
        }

        if (mods === Qt.ControlModifier && digit >= 1 && digit <= 6) {
          event.accepted = true
          var focusFlags = ["showName", "showPid", "showCpu", "showGpu", "showNet", "showFps"]
          var focusFlag = focusFlags[digit - 1]
          root.setFlag("focus", focusFlag, !root.showFocusFlag(focusFlag))
          root.shortcutHelpOpen = false
          return
        }

        if (mods === (Qt.ControlModifier | Qt.ShiftModifier) && digit >= 1 && digit <= 6) {
          event.accepted = true
          var globalFlags = ["showCpu", "showGpu", "showDisk", "showMem", "showNet", "showRes"]
          var globalFlag = globalFlags[digit - 1]
          var current = [root.showCpu, root.showGpu, root.showDisk, root.showMem, root.showNet, root.showRes]
          root.setFlag("global", globalFlag, !current[digit - 1])
          root.shortcutHelpOpen = false
          return
        }
      }
    }

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0.025, 0.03, 0.05, 0.88)
      border.color: Commons.Color.accent
      border.width: 2

      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.07)
      }

      MouseArea {
        anchors.fill: parent
        onClicked: root.exitShortcutHelp()
      }

      Rectangle {
        id: shortcutCard
        anchors.centerIn: parent
        width: Math.min(parent.width - Style.space(64), Style.space(1120))
        height: shortcutColumn.implicitHeight + Style.space(40)
        radius: Style.cornerRadius
        color: Qt.rgba(0.04, 0.05, 0.07, 0.97)
        border.color: Commons.Color.accent
        border.width: 1

        Column {
          id: shortcutColumn
          anchors.centerIn: parent
          width: parent.width - Style.space(40)
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.panelTitle()
            color: Commons.Color.accent
            font.family: root.uiFont
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: strings.t("shortcutSubtitle")
            color: root.uiFg
            font.family: root.uiFont
            font.pixelSize: Style.font.body
          }

          Row {
            width: parent.width
            spacing: Style.space(12)

            Repeater {
              model: 3
              delegate: Column {
                property int column: index
                width: (parent.width - Style.space(24)) / 3
                spacing: Style.space(2)

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: (root.panelColumn === column ? "▶ " : "  ")
                    + (column === 0 ? strings.t("focusInfo") : column === 1 ? strings.t("globalInfo") : strings.t("viewInfo"))
                  color: root.panelColumn === column ? Commons.Color.accent : Qt.darker(root.uiFg, 1.5)
                  font.family: root.uiFont
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }

                Repeater {
                  model: root.panelColumns()[column]
                  delegate: SettingsLine {
                    width: parent.width
                    label: modelData.label
                    state: modelData.state
                    selected: root.panelColumn === column && root.panelSelection(column) === index
                    editing: root.panelEditing && root.panelColumn === column && root.panelSelection(column) === index
                    onActivated: {
                      root.panelColumn = column
                      root.panelSetSelection(column, index)
                      root.panelConfirm()
                    }
                  }
                }
              }
            }
          }

          Button {
            text: strings.t("shortcutExit")
            foreground: root.uiFg
            fontSize: Style.font.body
            horizontalPadding: Style.space(14)
            verticalPadding: Style.space(5)
            onClicked: root.exitShortcutHelp()
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: strings.t("shortcutClick")
            color: Qt.darker(root.uiFg, 1.6)
            font.family: root.uiFont
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }

  function showFocusFlag(key) {
    return showFlag(focusEntry, key)
  }

  function nextRefresh(value) {
    var values = [250, 500, 1000, 2000, 5000, 10000]
    for (var i = 0; i < values.length; i++) if (values[i] > value) return values[i]
    return values[values.length - 1]
  }

  function previousRefresh(value) {
    var values = [250, 500, 1000, 2000, 5000, 10000]
    for (var i = values.length - 1; i >= 0; i--) if (values[i] < value) return values[i]
    return values[0]
  }

  component SettingsLine: Rectangle {
    id: settingLine
    property string label: ""
    property string state: ""
    property bool selected: false
    property bool editing: false
    signal activated()
    width: parent ? parent.width : 0
    height: Style.space(26)
    radius: Style.space(3)
    color: selected ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.18) : "transparent"
    border.color: (selected || editing) ? Commons.Color.accent : "transparent"
    border.width: editing ? 2 : (selected ? 1 : 0)

    Row {
      anchors.fill: parent
      anchors.leftMargin: Style.space(6)
      anchors.rightMargin: Style.space(6)
      spacing: Style.space(6)

      Text {
        width: Style.space(16)
        textFormat: Text.PlainText
        text: settingLine.selected ? "▶" : ""
        color: Commons.Color.accent
        font.family: root.uiFont
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        width: parent.width - Style.space(16) - Style.space(100) - Style.space(24)
        textFormat: Text.PlainText
        text: settingLine.label
        color: root.uiFg
        font.family: root.uiFont
        font.pixelSize: Style.font.bodySmall
        font.bold: settingLine.selected
        elide: Text.ElideRight
      }
      Text {
        width: Style.space(96)
        textFormat: Text.PlainText
        text: settingLine.editing ? "◀ " + settingLine.state + " ▶" : settingLine.state
        color: (settingLine.selected || settingLine.editing) ? Commons.Color.accent : Qt.darker(root.uiFg, 1.35)
        font.family: root.uiFont
        font.pixelSize: Style.font.bodySmall
        font.bold: settingLine.selected
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
      }
    }

    MouseArea {
      anchors.fill: parent
      onClicked: settingLine.activated()
    }
  }

  component ShortcutLine: Row {
    id: shortcut
    property string keys: ""
    property string label: ""
    property bool selected: false
    signal activated()
    width: 330
    height: Style.space(24)
    spacing: Style.space(8)

    Rectangle {
      width: Style.space(120)
      height: Style.space(20)
      anchors.verticalCenter: parent.verticalCenter
      radius: Style.space(3)
      color: shortcut.selected ? Commons.Color.accent : Qt.rgba(0.16, 0.18, 0.22, 0.95)
      border.color: Commons.Color.accent
      border.width: shortcut.selected ? 2 : 1

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: shortcut.keys
        color: shortcut.selected ? "#101010" : Commons.Color.accent
        font.family: root.uiFont
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    Text {
      width: parent.width - Style.space(128)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: shortcut.label
      color: shortcut.selected ? Commons.Color.accent : root.uiFg
      font.family: root.uiFont
      font.pixelSize: Style.font.bodySmall
      font.bold: shortcut.selected
      elide: Text.ElideRight
    }
  }

  component InfoLine: Row {
    id: info
    property string label: ""
    property string value: ""
    width: parent ? parent.width : 0
    height: Style.space(22)
    spacing: Style.space(8)

    Text {
      textFormat: Text.PlainText
      width: Style.space(68)
      text: info.label
      color: Qt.darker(root.uiFg, 1.5)
      font.family: root.uiFont
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
    Text {
      textFormat: Text.PlainText
      width: parent.width - Style.space(68) - Style.space(8)
      text: info.value
      color: root.uiFg
      font.family: root.uiFont
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
  }

  component Stepper: Row {
    id: step
    property string label: ""
    property string value: ""
    signal decrease()
    signal increase()
    width: parent ? parent.width : 0
    spacing: Style.space(6)

    Text {
      textFormat: Text.PlainText
      width: Style.space(82)
      text: step.label
      color: Qt.darker(root.uiFg, 1.4)
      font.family: root.uiFont
      font.pixelSize: Style.font.bodySmall
    }
    Button {
      text: "−"
      foreground: root.uiFg
      fontSize: Style.font.bodySmall
      horizontalPadding: Style.space(8)
      verticalPadding: Style.space(2)
      onClicked: step.decrease()
    }
    Text {
      textFormat: Text.PlainText
      width: Style.space(70)
      text: step.value
      horizontalAlignment: Text.AlignHCenter
      color: root.uiFg
      font.family: root.uiFont
      font.pixelSize: Style.font.bodySmall
    }
    Button {
      text: "+"
      foreground: root.uiFg
      fontSize: Style.font.bodySmall
      horizontalPadding: Style.space(8)
      verticalPadding: Style.space(2)
      onClicked: step.increase()
    }
  }

  component CheckRow: Item {
    id: check
    property string label: ""
    property bool checked: false
    signal toggled()
    width: 200
    height: Style.space(22)

    Text {
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - Style.space(44)
      text: check.label
      color: root.uiFg
      font.family: root.uiFont
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
    ToggleSwitch {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: check.checked
      interactive: false
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: check.toggled()
    }
  }

  component BarMetric: Rectangle {
    id: metric
    signal clicked(string key)
    property string metricKey: ""
    property string text: ""
    property bool warning: false
    property bool bold: false
    property real fontSize: Style.font.body
    property color foreground: root.uiFg
    property int fixedWidth: 0
    property int rowHeight: root.metricHeight
    implicitWidth: fixedWidth > 0 ? fixedWidth : label.implicitWidth
    implicitHeight: rowHeight
    width: implicitWidth
    height: rowHeight
    radius: Style.space(2)
    color: warning ? "#f2c94c" : "transparent"

    Text {
      id: label
      anchors.centerIn: parent
      text: metric.text
      textFormat: Text.PlainText
      color: metric.warning ? "#17140b" : metric.foreground
      font.family: root.uiFont
      font.pixelSize: metric.fontSize
      font.bold: metric.bold
      verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) root.openShortcutHelp()
        else root.openInfo(metric.metricKey || "")
      }
    }
  }
}
