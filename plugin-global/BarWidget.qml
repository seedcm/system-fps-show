import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The global half of the monitor. It reads the same state.json as the
// focused-window widget and draws only the whole-machine summary.
BarWidget {
  id: root
  moduleName: "seedcm.system-fps-show-global"

  property var snapshot: ({})
  property bool hasSnapshot: false
  property double clockNow: Date.now()

  readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/system-fps-show/state.json"
  readonly property var cpu: hasSnapshot ? (snapshot.cpu || ({})) : ({})
  readonly property var gpu: hasSnapshot ? (snapshot.gpu || ({})) : ({})
  readonly property var mem: hasSnapshot ? (snapshot.memory || ({})) : ({})
  readonly property var disk: hasSnapshot ? (snapshot.disk || ({})) : ({})
  readonly property var net: hasSnapshot ? (snapshot.network || ({})) : ({})
  readonly property var disp: hasSnapshot ? (snapshot.display || null) : null

  readonly property bool fresh: hasSnapshot
    && isNum(snapshot.generated_at)
    && (clockNow / 1000 - Number(snapshot.generated_at)) < 6

  readonly property bool largeBar: barSize >= 30
  readonly property real metricScale: largeBar ? Math.max(1.18, barSize / 26) : 1.0
  readonly property int metricHeight: largeBar ? 14 : 12

  readonly property real warnCpu: Number(root.setting("warnCpu", 90))
  readonly property real warnGpu: Number(root.setting("warnGpu", 90))
  readonly property real warnMem: Number(root.setting("warnMem", 90))
  readonly property real warnTemp: Number(root.setting("warnTemp", 80))
  readonly property real warnDisk: Number(root.setting("warnDisk", 90))
  readonly property real warnNetMBps: Number(root.setting("warnNetMBps", 0))

  readonly property real globalGpuPercent: isNum(gpu.global_percent)
    ? Number(gpu.global_percent)
    : (isNum(gpu.system_percent) ? Number(gpu.system_percent) : -1)
  readonly property real globalGpuTemp: isNum(gpu.global_temperature_c)
    ? Number(gpu.global_temperature_c)
    : (isNum(gpu.temperature_c) ? Number(gpu.temperature_c) : -1)
  readonly property real globalMemPercent: isNum(mem.system_percent)
    ? Number(mem.system_percent)
    : (isNum(mem.system_total_bytes) && Number(mem.system_total_bytes) > 0
      ? Number(mem.system_used_bytes) / Number(mem.system_total_bytes) * 100 : -1)
  readonly property real globalNetMBps: (Number(net.rx_bps || 0) + Number(net.tx_bps || 0)) / 1048576

  readonly property bool warnGlobalCpu: (warnCpu > 0 && isNum(cpu.system_percent) && Number(cpu.system_percent) >= warnCpu)
    || (warnTemp > 0 && isNum(cpu.temperature_c) && Number(cpu.temperature_c) >= warnTemp)
  readonly property bool warnGlobalGpu: (warnGpu > 0 && globalGpuPercent >= 0 && globalGpuPercent >= warnGpu)
    || (warnTemp > 0 && globalGpuTemp >= 0 && globalGpuTemp >= warnTemp)
  readonly property bool warnGlobalMem: warnMem > 0 && globalMemPercent >= 0 && globalMemPercent >= warnMem
  readonly property bool warnGlobalDisk: (warnDisk > 0 && isNum(disk.busy_percent) && Number(disk.busy_percent) >= warnDisk)
    || (warnTemp > 0 && isNum(disk.temperature_c) && Number(disk.temperature_c) >= warnTemp)
  readonly property bool warnGlobalNet: warnNetMBps > 0 && globalNetMBps >= warnNetMBps

  readonly property color uiFg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string uiFont: root.bar ? root.bar.fontFamily : Style.font.family

  implicitWidth: metrics.width + Style.space(14)
  implicitHeight: barSize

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

  function cpuText() {
    var value = isNum(cpu.system_percent) ? fmt(cpu.system_percent, 0) + "%" : "--"
    return "󰘚 " + value + tempSuffix(cpu.temperature_c)
  }

  function gpuText() {
    var value = globalGpuPercent >= 0 ? fmt(globalGpuPercent, 0) + "%" : "--"
    return "󰟽 " + value + tempSuffix(globalGpuTemp)
  }

  function diskText() {
    var rate = Number(disk.system_read_bps || 0) + Number(disk.system_write_bps || 0)
    var text = "󰋊 " + rateShort(rate)
    if (isNum(disk.busy_percent)) text += " " + fmt(disk.busy_percent, 0) + "%"
    return text + tempSuffix(disk.temperature_c)
  }

  function memText() {
    if (!isNum(mem.system_total_bytes)) return "󰍛 --"
    return "󰍛 " + bytesShort(mem.system_used_bytes) + "/" + bytesShort(mem.system_total_bytes)
  }

  function netText() {
    return "󰛳 ↓" + rateShort(net.rx_bps) + " ↑" + rateShort(net.tx_bps)
  }

  function resText() {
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

  function refresh() {
    stateFile.reload()
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.applyState(text())
    onLoadFailed: root.applyState("")
    onFileChanged: reload()
  }

  Timer {
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      root.clockNow = Date.now()
      stateFile.reload()
    }
  }

  Row {
    id: metrics
    anchors.centerIn: parent
    spacing: Style.space(6)

    BarMetric { text: root.cpuText(); warning: root.warnGlobalCpu; fixedWidth: Math.round(76 * root.metricScale); fontSize: Style.font.caption }
    BarMetric { text: root.gpuText(); warning: root.warnGlobalGpu; fixedWidth: Math.round(76 * root.metricScale); fontSize: Style.font.caption }
    BarMetric { text: root.diskText(); warning: root.warnGlobalDisk; fixedWidth: Math.round(132 * root.metricScale); fontSize: Style.font.caption }
    BarMetric { text: root.memText(); warning: root.warnGlobalMem; fixedWidth: Math.round(102 * root.metricScale); fontSize: Style.font.caption }
    BarMetric { text: root.netText(); warning: root.warnGlobalNet; fixedWidth: Math.round(127 * root.metricScale); fontSize: Style.font.caption }
    BarMetric { text: root.resText(); fixedWidth: Math.round(110 * root.metricScale); fontSize: Style.font.caption }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.RightButton
    cursorShape: Qt.ArrowCursor
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) root.refresh()
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipText())
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  component BarMetric: Rectangle {
    id: metric
    property string text: ""
    property bool warning: false
    property real fontSize: Style.font.caption
    property color foreground: root.uiFg
    property int fixedWidth: 0
    implicitWidth: fixedWidth > 0 ? fixedWidth : label.implicitWidth
    implicitHeight: root.metricHeight
    width: implicitWidth
    height: root.metricHeight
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
      verticalAlignment: Text.AlignVCenter
    }
  }
}
