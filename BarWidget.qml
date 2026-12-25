import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Placed twice: as the gauges, and with "part": "icon" as the button that
// opens the same window from elsewhere in the bar.
BarWidget {
  id: root
  moduleName: "mg.system-gauges"

  readonly property bool isIcon: setting("part", "gauges") === "icon"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property alias strings: strings

  // ---- one copy, of all on every monitor, measures and keeps the settings

  readonly property var copies: bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : []
  readonly property var leader: {
    // A copy still being built has no settings to give yet.
    for (var i = 0; i < copies.length; i++) if (copies[i] && copies[i].ownConfig) return copies[i]
    return root
  }
  readonly property bool leads: leader === root

  property var ownConfig: Model.parse("")
  property var ownCatalog: []
  property var ownReadings: ({})
  property var ownTexts: ({})
  // Set while the file cannot be read as ours, so it is never written over.
  property bool locked: false

  readonly property var config: leader.ownConfig
  readonly property var catalog: leader.ownCatalog
  readonly property var readings: leader.ownReadings
  readonly property var texts: leader.ownTexts

  FileView {
    id: file
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/system-gauges.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = Model.parse(text())
      root.locked = parsed === null
      if (parsed) root.ownConfig = parsed
      else console.warn("mg.system-gauges: " + path + " is not valid, so changes are not saved")
    }
  }

  function apply(next) {
    if (leader !== root) return leader.apply(next)
    if (locked) return
    ownConfig = next
    file.setText(JSON.stringify(next, null, 2) + "\n")
  }

  readonly property var shownIds: Model.members(config, config.set, catalog)
  readonly property var gauges: catalog.filter(function(gauge) { return root.shownIds.indexOf(gauge.id) >= 0 })
  readonly property bool anyOpen: copies.some(function(copy) { return copy && copy.opened === true })
  // An NVIDIA card is only asked while something shows it: asking keeps it awake.
  readonly property bool wantsGpu: anyOpen || shownIds.some(function(id) { return id.indexOf("gpu.") === 0 })
  readonly property var command: {
    var list = ["python3", decodeURIComponent(String(Qt.resolvedUrl("sampler.py")).replace(/^file:\/\//, "")), String(config.interval)]
    // Until the first line says what there is, it does not matter.
    return wantsGpu ? list.concat(["--gpu"]) : list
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

  // ---- colors: the theme's by name

  property var palette: ({})
  FileView {
    id: themeFile
    path: Commons.Color.currentThemePath + "/colors.toml"
    printErrors: false
    onLoaded: {
      var next = {}
      text().split("\n").forEach(function(line) {
        var match = line.match(/^\s*([a-z0-9_]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
        if (match) next[match[1]] = match[2]
      })
      root.palette = next
    }
  }
  Connections {
    target: Commons.Color
    function onBackgroundChanged() { themeFile.reload() }
    function onAccentChanged() { themeFile.reload() }
  }

  readonly property var numbered: ({ green: "color2", cyan: "color6", blue: "color4", magenta: "color5", orange: "bright_yellow" })
  function paint(name) {
    if (String(name).charAt(0) === "#") return name
    if (name === "foreground") return Commons.Color.foreground
    if (name === "accent") return Commons.Color.accent
    if (name === "red") return Commons.Color.urgent
    if (name === "yellow") return Commons.Color.warning
    return palette[name] || palette[numbered[name]] || Commons.Color.accent
  }

  function sameColor(a, b) { return String(paint(a)).toLowerCase() === String(paint(b)).toLowerCase() }

  // The theme's colors to pick from, without the ones it has twice.
  readonly property var tokens: {
    var seen = []
    return Model.TOKENS.filter(function(name) {
      var color = String(root.paint(name)).toLowerCase()
      return seen.indexOf(color) < 0 && seen.push(color) > 0
    })
  }

  // ---- a gauge, as the bar and the window show it

  function gaugeName(gauge) {
    if (gauge.label) return gauge.label
    var id = gauge.group === "fan" ? "fan" : String(gauge.id).replace(/^memory\.temp\d+$/, "memory.temp")
    var name = strings.t("gauge." + id, gauge.id)
    return gauge.n ? name.replace("%1", gauge.n) : name
  }
  function valueText(gauge) { return texts[gauge.id] || Model.format(gauge.kind, readings[gauge.id]) }
  function shareOf(gauge) { return Model.fraction(Model.peak(readings[gauge.id]), gauge, (config.gauges[gauge.id] || {}).max || 0) }
  function colorNow(gauge) {
    var value = Model.peak(readings[gauge.id])
    return paint(Model.colorOf(config, config.set, gauge, Model.slotFor(value === undefined ? 0 : value, Model.levels(config, gauge))))
  }
  function setName(id) {
    var own = config.sets.filter(function(set) { return set.id === id })[0]
    return own ? own.name : strings.t("set." + id)
  }
  function useSet(id) {
    if (leader.locked || Model.setIds(config).indexOf(id) < 0) return false
    var next = Model.parse(JSON.stringify(config))
    next.set = id
    apply(next)
    return true
  }
  function stepSet(step) {
    var ids = Model.setIds(config)
    useSet(ids[(ids.indexOf(config.set) + step + ids.length) % ids.length])
  }
  function setOption(key, value) {
    var next = Model.parse(JSON.stringify(config))
    next[key] = value
    apply(next)
  }

  // ---- window, opened by the shell through open, close and opened

  readonly property bool opened: panel.open
  property bool popoutSwitchClosing: false

  function open() {
    panel.ensureContent()
    if (panel.loadedContent) panel.loadedContent.reset()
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
    contentWidth: fittedContentWidth(Style.space(500))
    contentHeight: fittedContentHeight(loadedContentHeight)
    content: Component { SettingsPanel { host: root } }
  }

  ShellIpc {
    target: "mg.system-gauges"

    function set(id: string): bool { return root.useSet(id) }
    function next(): void { root.stepSet(1) }
    function style(name: string): bool {
      if (Model.STYLES.indexOf(name) < 0) return false
      root.setOption("style", name)
      return true
    }
    // As text: the shell hands every bool over as true.
    function icon(shown: string): bool {
      if (shown !== "true" && shown !== "false") return false
      root.setOption("icon", shown === "true")
      return !root.leader.locked
    }
  }

  // ---- the bar

  visible: !isIcon || config.icon || opened
  implicitWidth: !visible ? 0 : isIcon ? button.implicitWidth : vertical ? barSize : row.implicitWidth + Style.space(8)
  implicitHeight: !visible ? 0 : isIcon ? button.implicitHeight : vertical ? row.implicitHeight + Style.space(8) : barSize

  BarIconButton {
    id: button
    visible: root.isIcon
    anchors.fill: parent
    bar: root.bar
    text: "\u{F029A}"
    tooltipText: root.strings.t("icon.tip")
    onPressed: function(pressed) {
      if (pressed === Qt.RightButton) root.stepSet(1)
      else root.opened ? root.close() : root.open()
    }
  }

  Grid {
    id: row
    anchors.centerIn: parent
    columns: root.vertical ? 1 : -1
    rows: root.vertical ? -1 : 1

    Repeater {
      model: root.isIcon ? [] : root.gauges

      WidgetButton {
        id: item
        required property var modelData
        required property int index

        readonly property bool asBars: modelData.kind === "cores" && !root.vertical
        readonly property var value: root.readings[modelData.id]
        // Gauges of one kind stand together, a little apart from the next.
        readonly property int gap: index > 0 && root.gauges[index - 1] && root.gauges[index - 1].group !== modelData.group ? Style.space(6) : 0
        // On a taller bar the rings keep their size, with more room around them.
        readonly property int ring: root.config.style === "number"
          ? Math.min(root.barSize - Style.space(4), Style.space(22))
          : Math.min(root.barSize - Style.space(8), Style.space(18))
        readonly property int extent: (asBars ? bars.width : ring) + Style.space(4)

        bar: root.bar
        hasVisualContent: true
        labelVisible: false
        fixedWidth: root.vertical ? root.barSize : extent + gap
        fixedHeight: root.vertical ? extent + gap : root.barSize
        tooltipText: root.gaugeName(modelData) + "  " + root.valueText(modelData)
        onTooltipTextChanged: if (tooltipHovered && root.bar) root.bar.showTooltip(item, tooltipText)
        onPressed: function(pressed) {
          if (pressed === Qt.RightButton) root.stepSet(1)
          else root.opened ? root.close() : root.open()
        }

        Gauge {
          visible: !item.asBars
          width: item.ring
          x: root.vertical ? (parent.width - width) / 2 : item.gap + (parent.width - item.gap - width) / 2
          y: root.vertical ? item.gap + (parent.height - item.gap - height) / 2 : (parent.height - height) / 2
          fraction: root.shareOf(item.modelData)
          color: root.colorNow(item.modelData)
          foreground: item.foreground
          number: root.config.style === "number" ? Model.short(item.modelData.kind, Model.peak(item.value)) : ""
        }

        Cores {
          id: bars
          visible: item.asBars
          x: item.gap + Style.space(2)
          height: Math.min(root.barSize - Style.space(10), Style.space(16))
          anchors.verticalCenter: parent.verticalCenter
          values: item.asBars && Array.isArray(item.value) ? item.value : []
          color: root.colorNow(item.modelData)
          foreground: item.foreground
        }
      }
    }
  }
}
