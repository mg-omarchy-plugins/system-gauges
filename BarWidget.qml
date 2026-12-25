import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// A round gauge, which turns amber or red with the worst reading and
// opens the page with all of them.
BarWidget {
  id: root
  moduleName: "mg.system-gauges"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property alias strings: strings

  // ---- one copy, of all on every monitor, measures

  readonly property var copies: bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : []
  readonly property var leader: {
    // A copy still being built has nothing to give yet.
    for (var i = 0; i < copies.length; i++) if (copies[i] && copies[i].ownConfig) return copies[i]
    return root
  }
  readonly property bool leads: leader === root

  property var ownConfig: Model.parse("")
  property var ownCatalog: []
  property var ownReadings: ({})
  property var ownTexts: ({})

  readonly property var config: leader.ownConfig
  readonly property var catalog: leader.ownCatalog
  readonly property var readings: leader.ownReadings
  readonly property var texts: leader.ownTexts

  // Only ever read: the levels are changed by editing it.
  FileView {
    id: file
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/system-gauges.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = Model.parse(text())
      if (parsed) root.ownConfig = parsed
      else console.warn("mg.system-gauges: " + path + " is not valid, so it is not used")
    }
  }

  // Asking an NVIDIA card keeps it awake, so closely only while someone looks.
  readonly property bool watched: copies.some(function(copy) { return copy && copy.opened === true })
  readonly property var command: {
    var list = ["python3", decodeURIComponent(String(Qt.resolvedUrl("sampler.py")).replace(/^file:\/\//, "")), String(config.interval)]
    return watched ? list.concat(["--gpu"]) : list
  }
  readonly property string commandKey: leads ? command.join("\n") : ""
  onCommandKeyChanged: {
    sampler.running = false
    if (leads) restart.restart()
  }
  Component.onCompleted: if (leads) restart.restart()

  Timer {
    id: restart
    interval: 200
    onTriggered: {
      if (!root.leads || sampler.running) return
      sampler.command = root.command
      sampler.running = true
    }
  }
  Timer {
    id: retry
    interval: 5000
    onTriggered: restart.restart()
  }

  Process {
    id: sampler
    onExited: if (root.leads) retry.restart()
    stdout: SplitParser {
      onRead: function(line) {
        var data = null
        try { data = JSON.parse(line) } catch (error) { return }
        if (data.catalog) {
          if (JSON.stringify(data.catalog) !== JSON.stringify(root.ownCatalog)) root.ownCatalog = data.catalog
        } else {
          root.ownTexts = data.t || {}
          root.ownReadings = data.v || {}
        }
      }
    }
  }

  function levelColor(level) {
    return level === "critical" ? Commons.Color.urgent : level === "warning" ? Commons.Color.warning : ""
  }

  // ---- gauges

  // One the machine lacks still has a name and a place.
  function gauge(id) {
    for (var i = 0; i < catalog.length; i++) if (catalog[i].id === id) return catalog[i]
    return { id: id, group: id.split(".")[0], kind: "", min: 0, max: 0 }
  }
  function gaugeName(key, gauge) {
    var own = config.gauges[gauge.id]
    if (own && own.name) return own.name
    if (gauge.group === "fan") return gauge.label || strings.t("gauge.fan").arg(gauge.n)
    return strings.t("gauge." + key)
  }
  // Away from its section's heading, "Load" needs to say of what.
  readonly property var ambiguous: ["cpu.usage", "gpu.usage", "gpu.memory", "gpu.power", "memory.usage"]
  function fullName(gauge) {
    var named = (config.gauges[gauge.id] || {}).name
    return !named && ambiguous.indexOf(gauge.id) >= 0 ? strings.t("full." + gauge.id) : gaugeName(gauge.id, gauge)
  }
  function shareOf(gauge) { return Model.fraction(readings[gauge.id], gauge, (config.gauges[gauge.id] || {}).max || 0) }

  readonly property var worst: Model.worst(config, catalog, readings)
  readonly property string summary: worst.gauges.length === 0 ? strings.t("tip")
    : worst.gauges.map(function(gauge) {
      return root.fullName(gauge) + "  " + Model.format(gauge.kind, root.readings[gauge.id])
    }).join("\n")

  // ---- the page, opened by the shell through open, close and opened

  readonly property bool opened: panel.open
  property bool popoutSwitchClosing: false

  function open() {
    panel.ensureContent()
    panel.open = true
  }
  function close() { panel.open = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  KeyboardPanel {
    id: panel
    anchorItem: root
    bar: root.bar
    owner: root
    focusTarget: loadedContent
    contentWidth: fittedContentWidth(Style.space(620))
    contentHeight: fittedContentHeight(loadedContentHeight)
    content: Component { Page { host: root } }
  }

  // ---- the bar

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    labelVisible: false
    fixedWidth: root.vertical ? root.barSize : circle.width + Style.space(8)
    fixedHeight: root.vertical ? circle.height + Style.space(8) : root.barSize
    tooltipText: root.summary
    onTooltipTextChanged: if (tooltipHovered && root.bar) root.bar.showTooltip(button, tooltipText)
    onPressed: root.opened ? root.close() : root.open()

    readonly property color tint: root.levelColor(root.worst.level) || foreground

    // The glyph is a circle itself, larger here than the icons beside it.
    OpticalGlyph {
      id: circle
      anchors.centerIn: parent
      width: Math.min(root.barSize - Style.space(6), Style.space(20))
      height: width
      scale: button.pressScale
      text: "\u{F029A}"
      fontFamily: button.fontFamily
      fontSize: width
      paintedSize: width
      color: button.tint
    }
  }
}
