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
    var raw = String(root.setting("segments", "fps,cpu,gpu")).split(",")
    var out = []
    for (var i = 0; i < raw.length; i++) {
      var item = raw[i].trim()
      if (item !== "") out.push(item)
    }
    if (out.length === 0) out = ["fps", "cpu", "gpu"]
    return out
  }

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

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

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

  function barText() {
    if (!fresh) return "󰓅 --"
    var parts = []
    for (var i = 0; i < segments.length; i++) {
      if (segments[i] === "fps")
        parts.push("󰓅 " + (hasFps ? String(Math.round(fpsValue)) : "--"))
      else if (segments[i] === "cpu")
        parts.push("󰘚 " + (cpuValue >= 0 ? String(Math.round(cpuValue)) + "%" : "--"))
      else if (segments[i] === "gpu")
        parts.push("󰟽 " + (gpuValue >= 0 ? String(Math.round(gpuValue)) + "%" : "--"))
      else if (segments[i] === "mem")
        parts.push("󰍛 " + bytes((snapshot.memory || {}).process_bytes))
      else if (segments[i] === "disk")
        parts.push("󰋊 " + fmt((Number((snapshot.disk || {}).system_read_bps || 0)
          + Number((snapshot.disk || {}).system_write_bps || 0)) / 1048576, 1) + "M/s")
      else if (segments[i] === "res")
        parts.push("󰍹 " + (disp ? String(disp.width) + "×" + String(disp.height) : "--"))
    }
    return parts.join("  ")
  }

  function tooltipText() {
    if (!fresh) return strings.t("daemonDown")
    var parts = [win ? (win.title || win.class || strings.t("noWindow")) : strings.t("noWindow")]
    if (hasFps) parts.push(strings.t("fps") + " " + String(Math.round(fpsValue)))
    if (cpuValue >= 0) parts.push(strings.t("cpu") + " " + String(Math.round(cpuValue)) + "%")
    if (gpuValue >= 0) parts.push(strings.t("gpu") + " " + String(Math.round(gpuValue)) + "%")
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

  function cpuDetail() {
    if (!fresh || cpuValue < 0) return ""
    var detail = strings.t("system") + " " + fmt(cpu.system_percent, 1) + "%"
    if (isNum(proc.threads)) detail += " · " + strings.t("threads").arg(String(proc.threads))
    if (cpu.load && cpu.load.length) detail += " · " + strings.t("load") + " " + fmt(cpu.load[0], 2)
    return detail
  }

  function gpuDetail() {
    if (!fresh) return ""
    var detail = String(gpu.name || strings.t("noGpu"))
    if (isNum(gpu.memory_used_bytes) && isNum(gpu.memory_total_bytes))
      detail += " · " + bytes(gpu.memory_used_bytes) + " / " + bytes(gpu.memory_total_bytes)
    if (isNum(gpu.system_percent)) detail += " · " + strings.t("gpuSystem") + " " + fmt(gpu.system_percent, 1) + "%"
    if (isNum(gpu.temperature_c)) detail += " · " + fmt(gpu.temperature_c, 0) + "°C"
    return detail
  }

  function memoryDetail() {
    if (!fresh || !isNum(mem.system_total_bytes)) return ""
    return strings.t("system") + " " + bytes(mem.system_used_bytes) + " / " + bytes(mem.system_total_bytes)
  }

  function diskDetail() {
    if (!disk.paths || !disk.paths.length) return ""
    var item = disk.paths[0]
    return String(item.path) + " · " + fmt(item.used_percent, 0) + "% " + strings.t("used")
      + " · " + bytes(item.free_bytes) + " " + strings.t("free")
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

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText()
    tooltipText: root.tooltipText()
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
      else if (mouseButton === Qt.RightButton) root.refresh()
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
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
        value: root.cpuValue >= 0 ? root.fmt(root.cpuValue, 1) + "%" : "—"
        detail: root.cpuDetail()
      }

      MetricRow {
        glyph: "󰟽"
        label: strings.t("gpu")
        value: root.gpuValue >= 0 ? root.fmt(root.gpuValue, 1) + "%" : "—"
        detail: root.gpuDetail()
      }

      MetricRow {
        glyph: "󰍛"
        label: strings.t("memory")
        value: root.bytes(root.mem.process_bytes)
        detail: root.memoryDetail()
      }

      MetricRow {
        glyph: "󰋊"
        label: strings.t("disk")
        value: strings.t("read") + " " + root.rate(root.disk.system_read_bps)
          + "  ·  " + strings.t("write") + " " + root.rate(root.disk.system_write_bps)
        detail: root.diskDetail()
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
  }
}
