pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Model.js" as Model

// The settings and the readings, once for every bar and page. It measures
// while any of those is there.
Scope {
  id: root

  property int users: 0    // bars
  property int viewers: 0  // pages someone can see

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property alias strings: strings

  // ---- settings, only ever read: they are changed by editing the file

  property var config: Model.parse("")

  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/system-gauges.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = Model.parse(text())
      if (parsed) root.config = parsed
      else console.warn("mg.system-gauges: " + path + " is not valid, so it is not used")
    }
  }

  // ---- readings

  property var catalog: []
  property var readings: ({})
  property var texts: ({})

  // Asking an NVIDIA card keeps it awake, so closely only while someone looks.
  readonly property string wanted: users + viewers === 0 ? "" : config.interval + (viewers > 0 ? " --gpu" : "")
  onWantedChanged: {
    if (sampler.running) sampler.running = false
    else start()
  }
  function start() {
    if (!wanted || sampler.running) return
    sampler.asked = wanted
    sampler.command = ["python3", decodeURIComponent(String(Qt.resolvedUrl("sampler.py")).replace(/^file:\/\//, ""))].concat(wanted.split(" "))
    sampler.running = true
  }

  Timer { id: again; onTriggered: root.start() }

  Process {
    id: sampler
    property string asked: ""
    // Stopped to be asked something else, or gone by itself.
    onExited: { again.interval = asked === root.wanted ? 5000 : 50; again.restart() }
    stdout: SplitParser {
      onRead: function(line) {
        var data = null
        try { data = JSON.parse(line) } catch (error) { return }
        if (data.catalog) {
          if (JSON.stringify(data.catalog) !== JSON.stringify(root.catalog)) root.catalog = data.catalog
        } else {
          root.texts = data.t || {}
          root.readings = data.v || {}
        }
      }
    }
  }

  // ---- gauges

  // One the machine lacks still has a name and a place.
  function gauge(id) {
    for (var i = 0; i < catalog.length; i++) if (catalog[i].id === id) return catalog[i]
    return { id: id, group: id.split(".")[0], kind: "", min: 0, max: 0 }
  }
  function nameOf(gauge) {
    var own = config.gauges[gauge.id]
    if (own && own.name) return own.name
    if (gauge.group === "fan") return gauge.label || strings.t("gauge.fan").arg(gauge.n)
    return strings.t("gauge." + gauge.id)
  }
  function shareOf(gauge) { return Model.fraction(readings[gauge.id], gauge, (config.gauges[gauge.id] || {}).max || 0) }
  function colorOf(level) {
    return level === "critical" ? Commons.Color.urgent : level === "warning" ? Commons.Color.warning : ""
  }

  readonly property var worst: Model.worst(config, catalog, readings)
}
