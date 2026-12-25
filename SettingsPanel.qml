import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The window: which set the bar shows, the readings by name, and the colors of
// the set or of the gauge under the cursor.
PanelKeyCatcher {
  id: panel

  property var host: null
  readonly property var config: host ? host.config : Model.parse("")
  readonly property var own: Model.customSet(config, config.set)
  // An own set lists everything, so that gauges can be put in.
  readonly property var gauges: !host ? [] : own ? host.catalog : host.gauges
  readonly property int columns: 3

  // -1 is the set as a whole.
  property int cursor: -1
  readonly property var selected: cursor >= 0 && cursor < gauges.length ? gauges[cursor] : null
  readonly property string selectedId: selected ? selected.id : ""
  property bool naming: false
  property bool confirming: false

  // Keys go to a text field while one has them.
  blocked: !activeFocus
  implicitHeight: column.implicitHeight

  function reset() {
    cursor = -1
    naming = false
    confirming = false
  }
  function change(next) { host.apply(next) }
  function use(id) {
    if (id !== config.set) host.useSet(id)
    reset()
  }
  function create() {
    if (config.sets.length >= Model.MAX_SETS) return
    change(Model.withNewSet(config, host.strings.t("set.new"), host.catalog))
    cursor = -1
    rename()
  }
  function rename() {
    if (!own) return
    confirming = false
    cursor = -1
    naming = true
    nameField.text = own.name
    Qt.callLater(function() { nameField.forceActiveFocus(); nameField.selectAll() })
  }
  function endNaming() { naming = false; panel.forceActiveFocus() }
  function remove() {
    if (!own) return
    if (!confirming) { cursor = -1; confirming = true; return }
    change(Model.withoutSet(config, config.set))
    reset()
  }
  function toggle(id) { if (own && id) change(Model.withToggled(config, config.set, id)) }

  onMoveRequested: function(dx, dy) {
    confirming = false
    if (cursor < 0) { if (dx + dy > 0 && gauges.length > 0) cursor = 0; return }
    var next = cursor + dx + dy * columns
    if (next < 0) cursor = -1
    else if (next < gauges.length) cursor = next
  }
  onActivateRequested: toggle(selectedId)
  onTabRequested: function(direction) { host.stepSet(direction); reset() }
  onDeleteRequested: remove()
  onCloseRequested: confirming ? confirming = false : host.close()
  onTextKey: function(text) {
    if (text === "n") create()
    else if (text === "r") rename()
    else if (/^[1-9]$/.test(text)) {
      var id = Model.setIds(config)[Number(text) - 1]
      if (id) use(id)
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(12)

    Flow {
      width: parent.width
      spacing: Style.space(6)

      Repeater {
        model: Model.setIds(panel.config)

        Button {
          required property string modelData
          text: panel.host ? panel.host.setName(modelData) : ""
          selected: panel.config.set === modelData
          background: selected ? Style.selectedAccentFill : Style.normalFill
          foreground: Commons.Color.popups.text
          verticalPadding: Style.space(5)
          onClicked: panel.use(modelData)
        }
      }
      Button {
        text: "+"
        foreground: Commons.Color.popups.text
        verticalPadding: Style.space(5)
        onClicked: panel.create()
      }
    }

    Grid {
      id: tiles
      width: parent.width
      columns: panel.columns
      spacing: Style.space(4)

      Repeater {
        model: panel.gauges

        Rectangle {
          id: tile
          required property var modelData
          required property int index
          readonly property bool included: !!panel.host && panel.host.shownIds.indexOf(modelData.id) >= 0

          width: Math.floor((tiles.width - tiles.spacing * (panel.columns - 1)) / panel.columns)
          height: Style.space(38)
          radius: Style.cornerRadius
          color: panel.cursor === index || area.containsMouse ? Style.hoverFill : "transparent"
          border.width: panel.cursor === index ? 1 : 0
          border.color: Commons.Color.accent

          MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              panel.forceActiveFocus()
              panel.confirming = false
              panel.naming = false
              panel.cursor = tile.index
            }
            onDoubleClicked: panel.toggle(tile.modelData.id)
          }

          Item {
            anchors.fill: parent
            opacity: tile.included ? 1 : 0.35

            Gauge {
              id: ring
              x: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(22)
              fraction: panel.host.shareOf(tile.modelData)
              color: panel.host.colorNow(tile.modelData)
              foreground: Commons.Color.popups.text
            }
            Column {
              anchors.left: ring.right
              anchors.leftMargin: Style.space(8)
              anchors.right: parent.right
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter

              Text {
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: panel.host.gaugeName(tile.modelData)
                color: Commons.Color.popups.text
                opacity: 0.6
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
              Text {
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: panel.host.valueText(tile.modelData)
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
            }
          }
        }
      }
    }

    PanelSeparator { foreground: Commons.Color.popups.text }

    // What the colors below belong to.
    Item {
      width: parent.width
      height: Style.space(24)

      Text {
        visible: !panel.naming
        anchors.left: parent.left
        anchors.right: tools.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: {
          if (!panel.host) return ""
          if (panel.confirming) return panel.host.strings.t("confirm")
          return panel.selected ? panel.host.gaugeName(panel.selected) : panel.host.setName(panel.config.set) + " - " + panel.host.strings.t("set.whole")
        }
        color: panel.confirming ? Commons.Color.urgent : Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: true
      }
      TextField {
        id: nameField
        visible: panel.naming
        width: Style.space(200)
        height: parent.height
        verticalPadding: 0
        maximumLength: Model.MAX_NAME
        placeholderText: panel.host ? panel.host.strings.t("set.name") : ""
        foreground: Commons.Color.popups.text
        onAccepted: { panel.change(Model.withName(panel.config, panel.config.set, text)); panel.endNaming() }
        Keys.onEscapePressed: panel.endNaming()
      }

      Row {
        id: tools
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(4)

        Text {
          visible: !!panel.own && !!panel.selected
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: panel.host ? panel.host.strings.t("inSet") : ""
          color: Commons.Color.popups.text
          opacity: 0.6
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
        ToggleSwitch {
          visible: !!panel.own && !!panel.selected
          anchors.verticalCenter: parent.verticalCenter
          trackHeight: Style.space(14)
          cursorRing: false
          checked: !!panel.own && panel.own.gauges.indexOf(panel.selectedId) >= 0
          onToggled: panel.toggle(panel.selectedId)
        }
        PanelActionButton {
          visible: !!panel.own && !panel.selected
          iconText: "\u{F03EB}"
          foreground: Commons.Color.popups.text
          onClicked: panel.rename()
        }
        PanelActionButton {
          visible: !!panel.own && !panel.selected
          iconText: "\u{F01B4}"
          foreground: panel.confirming ? Commons.Color.urgent : Commons.Color.popups.text
          hoverColor: Commons.Color.urgent
          onClicked: panel.remove()
        }
        PanelActionButton {
          visible: Model.changed(panel.config, panel.config.set, panel.selectedId)
          iconText: "\u{F054D}"
          foreground: Commons.Color.popups.text
          onClicked: panel.change(Model.withDefaults(panel.config, panel.config.set, panel.selectedId))
        }
      }
    }

    Column {
      width: parent.width

      Repeater {
        model: Model.SLOTS

        ColorRow {
          id: colorRow
          required property string modelData
          readonly property var source: panel.selected ? panel.config.gauges[panel.selectedId] || {} : Model.setColors(panel.config, panel.config.set)
          readonly property var limits: panel.selected ? Model.levels(panel.config, panel.selected) : ({ warnAt: 0, critAt: 0 })
          readonly property string limitKey: modelData === "warning" ? "warnAt" : "critAt"
          readonly property real unitSize: panel.selected ? Model.unitSize(panel.selected.kind) : 1

          width: parent.width
          host: panel.host
          label: panel.host ? panel.host.strings.t(modelData) : ""
          own: source[modelData] !== undefined
          value: panel.selected ? Model.colorOf(panel.config, panel.config.set, panel.selected, modelData)
            : source[modelData] || (modelData === "warning" ? "yellow" : modelData === "critical" ? "red" : "")
          leveled: !!panel.selected && modelData !== "color"
          level: limits[limitKey] / unitSize
          unit: panel.selected ? Model.unit(panel.selected.kind) : ""
          onPicked: function(color) { panel.change(Model.withColor(panel.config, panel.config.set, panel.selectedId, modelData, color)) }
          onLevelPicked: function(level) { panel.change(Model.withLevel(panel.config, panel.selectedId, limitKey, level * unitSize)) }
          onDone: panel.forceActiveFocus()
        }
      }
    }

    PanelSeparator { foreground: Commons.Color.popups.text }

    Item {
      width: parent.width
      height: styles.height

      ButtonGroup {
        id: styles
        focusable: false
        fontSize: Style.font.bodySmall
        foreground: Commons.Color.popups.text
        background: "transparent"
        value: panel.config.style
        options: panel.host ? Model.STYLES.map(function(style) { return { value: style, label: panel.host.strings.t("style." + style) } }) : []
        onChanged: function(value) { panel.host.setOption("style", value) }
      }
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: panel.host ? panel.host.strings.t("icon") : ""
          color: Commons.Color.popups.text
          opacity: 0.6
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
        ToggleSwitch {
          anchors.verticalCenter: parent.verticalCenter
          trackHeight: Style.space(14)
          cursorRing: false
          checked: panel.config.icon
          onToggled: panel.host.setOption("icon", !panel.config.icon)
        }
      }
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: panel.host ? panel.host.strings.t(panel.own ? "hint.own" : "hint") : ""
      color: Commons.Color.popups.text
      opacity: 0.4
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }
}
