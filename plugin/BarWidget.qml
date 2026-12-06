import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Focused-window FPS plus the machine numbers behind it, in the right side of
// the bar. The daemon owns all collection; this file only displays a small
// state.json and never shells out once per tick.
BarWidget {
  id: root
  moduleName: "seedcm.system-fps-show"

  property var snapshot: ({})
  property bool hasSnapshot: false
  property bool popupOpen: false
  property bool copied: false
  property double clockNow: Date.now()

  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
  readonly property string statePath: runtimeDir ? runtimeDir + "/system-fps-show/state.json" : ""

  readonly property var win: hasSnapshot ? (snapshot.window || null) : null
  readonly property var proc: hasSnapshot ? (snapshot.process || ({})) : ({})
  readonly property var fps: hasSnapshot ? (snapshot.fps || ({})) : ({})
  readonly property var cpu: hasSnapshot ? (snapshot.cpu || ({})) : ({})
  readonly property var gpu: hasSnapshot ? (snapshot.gpu || ({})) : ({})
  readonly property var mem: hasSnapshot ? (snapshot.memory || ({})) : ({})
  readonly property var disk: hasSnapshot ? (snapshot.disk || ({})) : ({})
  readonly property var net: hasSnapshot ? (snapshot.network || ({})) : ({})
  readonly property var disp: hasSnapshot ? (snapshot.display || null) : null

  readonly property bool fresh: hasSnapshot
    && isNum(snapshot.generated_at)
    && (clockNow / 1000 - Number(snapshot.generated_at)) < 6

  readonly property bool hasFps: fresh
    && fps.available === true
    && isNum(fps.value)

  readonly property real fpsValue: hasFps ? Number(fps.value) : 0
  readonly property real cpuValue: fresh && isNum(cpu.process_percent) ? Number(cpu.process_percent) : -1
  readonly property real gpuValue: {
    if (!fresh) return -1
    if (isNum(gpu.process_percent)) return Number(gpu.process_percent)
    if (isNum(gpu.system_percent)) return Number(gpu.system_percent)
    return -1
  }

  readonly property var segments: {
    var raw = String(root.setting("segments", "cpu,gpu,fps,net,mem,disk,res")).split(",")
    var out = []
    for (var i = 0; i < raw.length; i++) {
      var item = raw[i].trim()
      if (item !== "") out.push(item)
    }
    if (out.length === 0) out = ["cpu", "gpu", "fps", "net", "mem", "disk", "res"]
    return out
  }

  readonly property bool compact: {
    var value = root.setting("compact", false)
    return root.vertical || value === true || String(value).toLowerCase() === "true"
  }
  readonly property bool line1Visible: hasSegment("cpu") || hasSegment("gpu") || hasSegment("fps") || hasSegment("net")
  readonly property bool line2Visible: !compact && (hasSegment("mem") || hasSegment("disk") || hasSegment("res"))
  readonly property real cpuTemperature: isNum(cpu.temperature_c) ? Number(cpu.temperature_c) : -1
  readonly property real gpuTemperature: isNum(gpu.temperature_c) ? Number(gpu.temperature_c) : -1
  readonly property real diskTemperature: isNum(disk.temperature_c) ? Number(disk.temperature_c) : -1
  readonly property bool hasThermal: isNum(cpu.temperature_c) || isNum(gpu.temperature_c) || isNum(disk.temperature_c)
  readonly property real cpuDisplayValue: cpuValue >= 0 ? cpuValue
    : (fresh && isNum(cpu.system_percent) ? Number(cpu.system_percent) : -1)

  readonly property var history: {
    if (!hasSnapshot || !fps.history || !fps.history.length) return []
    return fps.history.slice(-60)
  }
  readonly property real historyMax: {
    var maximum = 1
    for (var i = 0; i < history.length; i++) {
      var value = Number(history[i])
      if (value > maximum) maximum = value
    }
    return maximum
  }

  readonly property color uiFg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string uiFont: root.bar ? root.bar.fontFamily : Style.font.family

  implicitWidth: barContent.width + Style.space(14)
  implicitHeight: barSize

  function isNum(value) {
    return value !== null && value !== undefined && !isNaN(Number(value))
  }

  function fmt(value, digits) {
    if (!isNum(value)) return "—"
    return Commons.I18n.formatNumber(Number(value), digits === undefined ? 1 : digits)
  }

  function bytes(value) {
    if (!isNum(value)) return "—"
    var units = ["B", "KiB", "MiB", "GiB", "TiB"]
    var number = Number(value)
    var unit = 0
    while (number >= 1024 && unit < units.length - 1) {
      number /= 1024
      unit += 1
    }
    return Commons.I18n.formatNumber(number, unit === 0 ? 0 : 1) + " " + units[unit]
  }

  function rate(value) {
    return isNum(value) ? bytes(value) + "/s" : "—"
  }

  // Window titles and class names come from other processes. Escape them for
  // the shared tooltip sink, which does not promise a plain-text format.
  function sanitize(value) {
    return String(value === null || value === undefined ? "" : value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
  }

  function hasSegment(name) {
    return segments.indexOf(name) !== -1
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

  function fpsBar() {
    if (!fresh) return "󰓅 --"
    return "󰓅 " + (hasFps ? String(Math.round(fpsValue)) : "--")
  }

  function cpuBar() {
    var value = win ? cpuValue : (fresh && isNum(cpu.system_percent) ? Number(cpu.system_percent) : -1)
    return "󰘚 " + (value >= 0 ? String(Math.round(value)) + "%" : "--") + tempSuffix(cpuTemperature)
  }

  function gpuBar() {
    var value = gpuValue
    if (!win && isNum(gpu.system_percent)) value = Number(gpu.system_percent)
    return "󰟽 " + (value >= 0 ? String(Math.round(value)) + "%" : "--") + tempSuffix(gpuTemperature)
  }

  function memBar() {
    var value = win ? mem.process_bytes : mem.system_used_bytes
    return "󰍛 " + bytesShort(value)
  }

  function diskBar() {
    var read = win ? Number(disk.process_read_bps || 0) : Number(disk.system_read_bps || 0)
    var write = win ? Number(disk.process_write_bps || 0) : Number(disk.system_write_bps || 0)
    return "󰋊 " + rateShort(read + write) + tempSuffix(diskTemperature)
  }

  function resBar() {
    return "󰍹 " + (disp ? String(disp.width) + "×" + String(disp.height) : "--")
  }

  function netBar() {
    if (!fresh) return "󰛳 --"
    return "󰛳 ↓" + rateShort(net.rx_bps) + " ↑" + rateShort(net.tx_bps)
  }

  function tooltipText() {
    if (!fresh) return strings.t("daemonDown")
    var parts = [win ? (win.title || win.class || strings.t("noWindow")) : strings.t("noWindow")]
    if (hasFps) parts.push(strings.t("fps") + " " + String(Math.round(fpsValue)))
    if (cpuValue >= 0 || cpuTemperature >= 0) {
      var cpuPart = strings.t("cpu") + " " + (cpuValue >= 0 ? String(Math.round(cpuValue)) + "%" : "")
      if (cpuTemperature >= 0) cpuPart += " " + fmt(cpuTemperature, 0) + "°C"
      parts.push(cpuPart.trim())
    }
    if (gpuValue >= 0 || gpuTemperature >= 0) {
      var gpuPart = strings.t("gpu") + " " + (gpuValue >= 0 ? String(Math.round(gpuValue)) + "%" : "")
      if (gpuTemperature >= 0) gpuPart += " " + fmt(gpuTemperature, 0) + "°C"
      parts.push(gpuPart.trim())
    }
    parts.push(strings.t("memory") + " " + bytesShort(win ? mem.process_bytes : mem.system_used_bytes))
    var read = win ? disk.process_read_bps : disk.system_read_bps
    var write = win ? disk.process_write_bps : disk.system_write_bps
    var diskPart = strings.t("disk") + " " + rateShort((Number(read) || 0) + (Number(write) || 0))
    if (diskTemperature >= 0) diskPart += " " + fmt(diskTemperature, 0) + "°C"
    parts.push(diskPart)
    if (disp) parts.push(String(disp.width) + "×" + String(disp.height))
    return sanitize(parts.join("  ·  "))
  }

  function headerTitle() {
    if (!fresh) return strings.t("daemonDown")
    if (!win) return strings.t("noWindow")
    return win.title || win.class || strings.t("noWindow")
  }

  function headerDetail() {
    if (!fresh) return "system-fps-show.service"
    if (!win) return "system-fps-show"
    var detail = String(win.class || "")
    var processName = String(proc.name || "")
    if (processName !== "" && processName !== detail)
      detail += (detail !== "" ? " · " : "") + processName
    if (win.pid) detail += (detail !== "" ? " · " : "") + "pid " + String(win.pid)
    return detail
  }

  function sourceText() {
    if (!hasFps) return strings.t("unavailable")
    if (fps.idle === true) return strings.t("idle")
    if (fps.source === "probe") {
      var api = ""
      if (fps.api === "vulkan") api = strings.t("api.vulkan")
      else if (fps.api === "opengl") api = strings.t("api.opengl")
      else if (fps.api) api = String(fps.api)
      return strings.t("source.probe") + (api !== "" ? " · " + api : "")
    }
    if (fps.source === "mangohud") return strings.t("source.mangohud")
    return String(fps.source || strings.t("unavailable"))
  }

  function mhzText(value) {
    if (!isNum(value)) return ""
    var mhz = Number(value)
    if (mhz >= 1000) return Commons.I18n.formatNumber(mhz / 1000, 2) + " GHz"
    return Commons.I18n.formatNumber(mhz, 0) + " MHz"
  }

  function cpuDetail() {
    if (!fresh) return ""
    var parts = []
    if (isNum(cpu.system_percent)) parts.push(strings.t("system") + " " + fmt(cpu.system_percent, 1) + "%")
    if (isNum(cpu.temperature_c)) parts.push(fmt(cpu.temperature_c, 0) + "°C")
    if (isNum(cpu.frequency_max_mhz)) parts.push(mhzText(cpu.frequency_max_mhz))
    if (isNum(cpu.frequency_cap_mhz)) parts.push("max " + mhzText(cpu.frequency_cap_mhz))
    return parts.join(" · ")
  }

  function cpuDetail2() {
    if (!fresh) return ""
    var parts = []
    if (isNum(proc.threads)) parts.push(strings.t("threads").arg(String(proc.threads)))
    if (cpu.load && cpu.load.length) parts.push(strings.t("load") + " " + fmt(cpu.load[0], 2))
    if (cpu.governor) parts.push(String(cpu.governor))
    return parts.join(" · ")
  }

  function gpuDetail() {
    return fresh ? String(gpu.name || strings.t("noGpu")) : ""
  }

  function gpuDetail2() {
    if (!fresh) return ""
    var parts = []
    if (isNum(gpu.system_percent)) parts.push(strings.t("system") + " " + fmt(gpu.system_percent, 1) + "%")
    if (isNum(gpu.temperature_c)) parts.push(fmt(gpu.temperature_c, 0) + "°C")
    if (isNum(gpu.frequency_mhz)) parts.push(mhzText(gpu.frequency_mhz))
    if (isNum(gpu.memory_used_bytes) && isNum(gpu.memory_total_bytes))
      parts.push(strings.t("vram") + " " + fmt(gpu.memory_used_bytes / 1073741824, 1) + "/" + fmt(gpu.memory_total_bytes / 1073741824, 1) + " GiB")
    if (isNum(gpu.power_w)) parts.push(fmt(gpu.power_w, 1) + " W")
    return parts.join(" · ")
  }

  function memoryDetail() {
    if (!fresh || !isNum(mem.system_total_bytes)) return ""
    var parts = [strings.t("system") + " " + bytes(mem.system_used_bytes) + " / " + bytes(mem.system_total_bytes)]
    if (isNum(mem.process_percent)) parts.push(fmt(mem.process_percent, 1) + "%")
    return parts.join(" · ")
  }

  function memoryDetail2() {
    if (!fresh || !isNum(mem.swap_total_bytes) || Number(mem.swap_total_bytes) <= 0) return ""
    return strings.t("swap") + " " + bytes(mem.swap_used_bytes) + " / " + bytes(mem.swap_total_bytes)
  }

  function diskValue() {
    var read = win ? disk.process_read_bps : disk.system_read_bps
    var write = win ? disk.process_write_bps : disk.system_write_bps
    return strings.t("read") + " " + rate(read) + "  ·  " + strings.t("write") + " " + rate(write)
  }

  function diskDetail() {
    if (!fresh) return ""
    var parts = [
      strings.t("system") + " " + strings.t("read") + " " + rate(disk.system_read_bps)
        + " " + strings.t("write") + " " + rate(disk.system_write_bps)
    ]
    if (isNum(disk.busy_percent)) parts.push(strings.t("busy") + " " + fmt(disk.busy_percent, 1) + "%")
    return parts.join(" · ")
  }

  function diskDetail2() {
    if (!fresh) return ""
    var parts = []
    if (disk.devices && disk.devices.length) {
      var temps = []
      for (var i = 0; i < Math.min(2, disk.devices.length); i++) {
        var device = disk.devices[i]
        if (isNum(device.temperature_c))
          temps.push(String(device.name) + " " + fmt(device.temperature_c, 0) + "°C")
      }
      if (temps.length) parts.push(temps.join(" · "))
    }
    if (disk.paths && disk.paths.length) {
      var item = disk.paths[0]
      parts.push(String(item.path) + " " + fmt(item.used_percent, 0) + "% " + strings.t("used")
        + " · " + bytes(item.free_bytes) + " " + strings.t("free"))
    }
    return parts.join(" · ")
  }

  function thermalValue() {
    var cpuPart = isNum(cpu.temperature_c) ? fmt(cpu.temperature_c, 0) + "°" : "—"
    var gpuPart = isNum(gpu.temperature_c) ? fmt(gpu.temperature_c, 0) + "°" : "—"
    var diskPart = isNum(disk.temperature_c) ? fmt(disk.temperature_c, 0) + "°" : "—"
    return "CPU " + cpuPart + " · GPU " + gpuPart + " · " + strings.t("disk") + " " + diskPart
  }

  function thermalDetail() {
    var parts = []
    if (cpu.temperature_label) parts.push(String(cpu.temperature_label))
    if (gpu.adapters && gpu.adapters.length) {
      for (var i = 0; i < gpu.adapters.length; i++) {
        var adapter = gpu.adapters[i]
        if (!isNum(adapter.temperature_c)) continue
        parts.push(String(adapter.vendor || adapter.name).toUpperCase() + " " + fmt(adapter.temperature_c, 0) + "°C")
      }
    }
    if (disk.devices && disk.devices.length) {
      for (var j = 0; j < disk.devices.length; j++) {
        var device = disk.devices[j]
        if (!isNum(device.temperature_c)) continue
        parts.push(String(device.name) + " " + fmt(device.temperature_c, 0) + "°C")
      }
    }
    return parts.join(" · ")
  }

  function networkValue() {
    if (!fresh) return "—"
    return "↓ " + rate(net.rx_bps) + "  ·  ↑ " + rate(net.tx_bps)
  }

  function networkDetail() {
    if (!fresh) return ""
    var parts = [strings.t("system")]
    if (net.interfaces && net.interfaces.length) {
      for (var i = 0; i < Math.min(2, net.interfaces.length); i++) {
        var item = net.interfaces[i]
        parts.push(String(item.name) + " ↓" + rateShort(item.rx_bps) + " ↑" + rateShort(item.tx_bps))
      }
    }
    return parts.join(" · ")
  }

  function displayDetail() {
    if (!fresh || !disp) return ""
    var parts = []
    if (win && win.size) parts.push(strings.t("windowSize") + " " + win.size.width + "×" + win.size.height)
    parts.push(strings.t("scale") + " " + fmt(disp.scale, 2))
    return parts.join(" · ")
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
      // A write landed between reads; the next reload will pick it up.
    }
  }

  function copyLaunch() {
    if (!root.bar) return
    root.bar.run("printf '%s' 'fps-launch %command%' | wl-copy")
    copied = true
    copiedTimer.restart()
  }

  function startDaemon() {
    if (root.bar) root.bar.run("systemctl --user start system-fps-show.service")
  }

  function restartDaemon() {
    if (root.bar) root.bar.run("systemctl --user restart system-fps-show.service")
  }

  function refresh() {
    stateFile.reload()
  }

  function close() {
    popupOpen = false
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // Reachable from a keybinding:
  //   omarchy-shell seedcm.system-fps-show toggle
  ShellIpc {
    target: "seedcm.system-fps-show"

    function toggle(): void { root.popupOpen = !root.popupOpen }
    function open(): void { root.popupOpen = true }
    function close(): void { root.popupOpen = false }
    function refresh(): void { root.refresh() }
  }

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
    id: stateTimer
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      root.clockNow = Date.now()
      stateFile.reload()
    }
  }

  Timer {
    id: copiedTimer
    interval: 1600
    onTriggered: root.copied = false
  }

  Item {
    id: barContent
    anchors.centerIn: parent
    width: barColumn.width
    height: barColumn.height
    opacity: mouseArea.pressed ? 0.55 : 1

    Behavior on opacity {
      NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }


    Item {
      id: barColumn
      width: Math.max(row1.implicitWidth, row2.visible ? row2.implicitWidth : 0)
      height: root.line2Visible ? Style.space(24) : Style.space(13)

      Row {
        id: row1
        visible: root.line1Visible || !root.fresh
        y: 0
        height: Style.space(13)
        spacing: Style.space(7)

        Text {
          textFormat: Text.PlainText
          visible: root.fresh && root.hasSegment("cpu")
          text: root.cpuBar()
          color: root.uiFg
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Style.font.caption
        }
        Text {
          textFormat: Text.PlainText
          visible: root.fresh && root.hasSegment("gpu")
          text: root.gpuBar()
          color: root.uiFg
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Style.font.caption
        }
        Text {
          textFormat: Text.PlainText
          visible: root.hasSegment("fps") || !root.fresh
          text: root.fpsBar()
          color: Commons.Color.accent
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        Text {
          textFormat: Text.PlainText
          visible: root.fresh && root.hasSegment("net")
          text: root.netBar()
          color: root.uiFg
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Style.font.caption
        }
      }

      Row {
        id: row2
        visible: root.fresh && root.line2Visible
        y: row1.visible ? Style.space(13) : 0
        height: Style.space(11)
        spacing: Style.space(7)

        Text {
          textFormat: Text.PlainText
          visible: root.hasSegment("mem")
          text: root.memBar()
          color: Qt.darker(root.uiFg, 1.45)
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Style.font.caption - 1)
        }
        Text {
          textFormat: Text.PlainText
          visible: root.hasSegment("disk")
          text: root.diskBar()
          color: Qt.darker(root.uiFg, 1.45)
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Style.font.caption - 1)
        }
        Text {
          textFormat: Text.PlainText
          visible: root.hasSegment("res")
          text: root.resBar()
          color: Qt.darker(root.uiFg, 1.45)
          height: parent.height
          verticalAlignment: Text.AlignVCenter
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Style.font.caption - 1)
        }
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: function(mouse) {
      if (mouse.button === Qt.LeftButton) root.popupOpen = !root.popupOpen
      else if (mouse.button === Qt.RightButton) root.refresh()
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipText())
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(420))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(9)

      Row {
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: "󰍹"
          color: Commons.Color.accent
          font.family: root.uiFont
          font.pixelSize: Style.font.subtitle
        }

        Column {
          width: parent.width - Style.space(24)
          spacing: Style.space(2)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.headerTitle()
            color: root.uiFg
            font.family: root.uiFont
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
          }
          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.headerDetail()
            color: Qt.darker(root.uiFg, 1.7)
            font.family: root.uiFont
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }
      }

      Rectangle {
        width: parent.width
        height: 1
        color: Qt.darker(root.uiFg, 3.0)
        opacity: 0.55
      }

      Row {
        width: parent.width
        spacing: Style.space(10)

        Text {
          textFormat: Text.PlainText
          text: root.hasFps ? String(Math.round(root.fpsValue)) : "—"
          color: root.hasFps ? Commons.Color.accent : Qt.darker(root.uiFg, 2.0)
          font.family: root.uiFont
          font.pixelSize: Style.font.displayLarge
          font.bold: true
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(1)

          Text {
            textFormat: Text.PlainText
            text: strings.t("fps")
            color: Qt.darker(root.uiFg, 1.4)
            font.family: root.uiFont
            font.pixelSize: Style.font.bodySmall
          }
          Text {
            textFormat: Text.PlainText
            text: root.hasFps
              ? root.fmt(root.fps.frametime_ms, 2) + " ms"
              : strings.t("unavailable")
            color: root.uiFg
            font.family: root.uiFont
            font.pixelSize: Style.font.bodySmall
          }
        }

      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        horizontalAlignment: Text.AlignRight
        text: root.sourceText()
        color: Commons.Color.accent
        font.family: root.uiFont
        font.pixelSize: Style.font.caption
      }

      Item {
        width: parent.width
        height: visible ? Style.space(24) : 0
        visible: root.hasFps && root.history.length > 1

        Row {
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          spacing: 1

          Repeater {
            model: root.history
            Rectangle {
              width: 3
              height: Math.max(2, (Number(modelData) / root.historyMax) * Style.space(22))
              color: Commons.Color.accent
              opacity: 0.4 + 0.6 * (Number(modelData) / root.historyMax)
            }
          }
        }
      }

      MetricRow {
        glyph: "󰘚"
        label: strings.t("cpu")
        value: root.cpuDisplayValue >= 0 ? root.fmt(root.cpuDisplayValue, 1) + "%" : "—"
        detail: root.cpuDetail()
        detail2: root.cpuDetail2()
      }

      MetricRow {
        glyph: "󰟽"
        label: strings.t("gpu")
        value: root.gpuValue >= 0 ? root.fmt(root.gpuValue, 1) + "%" : "—"
        detail: root.gpuDetail()
        detail2: root.gpuDetail2()
      }

      MetricRow {
        glyph: "󰔏"
        label: strings.t("temperature")
        value: root.thermalValue()
        detail: root.thermalDetail()
        visible: root.fresh && root.hasThermal
      }

      MetricRow {
        glyph: "󰍛"
        label: strings.t("memory")
        value: root.win ? root.bytes(root.mem.process_bytes) : root.bytes(root.mem.system_used_bytes)
        detail: root.memoryDetail()
        detail2: root.memoryDetail2()
      }

      MetricRow {
        glyph: "󰋊"
        label: strings.t("disk")
        value: root.diskValue()
        detail: root.diskDetail()
        detail2: root.diskDetail2()
      }

      MetricRow {
        glyph: "󰛳"
        label: strings.t("network")
        value: root.networkValue()
        detail: root.networkDetail()
      }

      MetricRow {
        glyph: "󰍹"
        label: strings.t("resolution")
        value: root.disp
          ? String(root.disp.width) + "×" + String(root.disp.height)
            + " · " + root.fmt(root.disp.refresh_hz, 0) + " Hz"
          : "—"
        detail: root.displayDetail()
      }

      Rectangle {
        width: parent.width
        visible: root.fresh && !root.hasFps && root.fps.hint === "launch_probe"
        height: visible ? hintColumn.implicitHeight + Style.space(16) : 0
        radius: Style.cornerRadius
        color: Style.normalFillFor(root.uiFg, Commons.Color.accent)

        Column {
          id: hintColumn
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.space(10)
          anchors.rightMargin: Style.space(10)
          spacing: Style.space(3)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: strings.t("launchHint")
            color: root.uiFg
            font.family: root.uiFont
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }
          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: strings.t("launchValue")
            color: Commons.Color.accent
            font.family: root.uiFont
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
        }
      }

      Column {
        width: parent.width
        visible: !root.fresh
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: strings.t("daemonHint")
          color: Qt.darker(root.uiFg, 1.4)
          font.family: root.uiFont
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        Button {
          text: root.fresh ? strings.t("copyLaunch") : strings.t("startDaemon")
          foreground: root.uiFg
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(10)
          verticalPadding: Style.space(5)
          onClicked: {
            if (root.fresh) root.copyLaunch()
            else root.startDaemon()
          }
        }

        Item { width: Math.max(0, parent.width - Style.space(170)); height: 1 }

        Button {
          visible: root.fresh
          text: root.copied ? strings.t("copied") : strings.t("restartDaemon")
          foreground: Qt.darker(root.uiFg, 1.25)
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(10)
          verticalPadding: Style.space(5)
          onClicked: root.restartDaemon()
        }
      }
    }
  }

  component MetricRow: Column {
    id: metric
    property string glyph: ""
    property string label: ""
    property string value: ""
    property string detail: ""
    property string detail2: ""
    width: column.width
    spacing: Style.space(2)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        width: Style.space(20)
        text: metric.glyph
        color: Commons.Color.accent
        font.family: root.uiFont
        font.pixelSize: Style.font.body
      }
      Text {
        textFormat: Text.PlainText
        width: Style.space(58)
        text: metric.label
        color: Qt.darker(root.uiFg, 1.5)
        font.family: root.uiFont
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }
      Text {
        textFormat: Text.PlainText
        width: parent.width - Style.space(20) - Style.space(58) - Style.space(16)
        text: metric.value
        color: root.uiFg
        font.family: root.uiFont
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }
    }

    Text {
      textFormat: Text.PlainText
      x: Style.space(28)
      width: parent.width - Style.space(28)
      text: metric.detail
      visible: metric.detail !== ""
      color: Qt.darker(root.uiFg, 1.8)
      font.family: root.uiFont
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    Text {
      textFormat: Text.PlainText
      x: Style.space(28)
      width: parent.width - Style.space(28)
      text: metric.detail2
      visible: metric.detail2 !== ""
      color: Qt.darker(root.uiFg, 2.0)
      font.family: root.uiFont
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }
}
