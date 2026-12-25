import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Every gauge at once, laid out as Omarchy's own panels are.
PanelKeyCatcher {
  id: page

  property var host: null
  property real clock: Date.now()

  readonly property color foreground: Commons.Color.popups.text
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property var claude: Model.claudeLimits(limitsFile.content, clock)
  readonly property var plan: Model.layout(host ? host.catalog : [], claude !== null)

  readonly property real gap: Style.space(10)
  readonly property real margin: Style.space(12)
  readonly property real cell: (width - gap * plan.gaps) / plan.columns
  // Where a box's content starts, and how high a row of dials and the last row are.
  readonly property real inset: margin + sampleHeading.implicitHeight + Style.space(8)
  readonly property real rowHeight: inset + sampleDial.implicitHeight + margin
  readonly property real lastHeight: inset + Style.space(36) + margin

  implicitHeight: column.implicitHeight
  onCloseRequested: host.close()

  // Omarchy's agents panel keeps this file; only the limits are used.
  FileView {
    id: limitsFile
    property string content: ""
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/agents/usage/claude.json"
    printErrors: false
    onLoaded: { page.clock = Date.now(); content = text() }
    onLoadFailed: content = ""
  }
  Timer {
    interval: 30000
    repeat: true
    triggeredOnStart: true
    running: !!page.host && page.host.opened
    onTriggered: limitsFile.reload()
  }

  Dial { id: sampleDial; visible: false; name: "0" }
  PanelSectionHeader { id: sampleHeading; visible: false; text: "0" }

  // A group of gauges with its heading, at its place on the grid.
  component Box: Rectangle {
    id: box
    property var place: ({ card: 0, column: 0, columns: 1, row: 0, rows: 1 })
    property string title: ""

    x: page.gap * place.card + page.cell * place.column
    y: (page.rowHeight + page.gap) * place.row
    width: page.cell * place.columns + page.gap * (place.gaps || 0)
    height: place.row === page.plan.rows - 1 ? page.lastHeight : page.rowHeight * place.rows + page.gap * (place.rows - 1)
    color: "transparent"
    radius: Style.cornerRadius
    border.width: Style.spacing.hairline
    border.color: Util.alpha(page.foreground, 0.3)

    PanelSectionHeader {
      x: page.margin
      y: page.margin - Style.space(2)
      text: box.title.toUpperCase()
      foreground: page.foreground
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(10)

    PanelHero {
      foreground: page.foreground
      iconComponent: Component {
        OpticalGlyph {
          width: Style.font.display
          height: width
          text: "\u{F029A}"
          fontSize: Style.font.display
          paintedSize: Style.font.display
          color: page.host.levelColor(page.host.worst.level) || page.foreground
        }
      }
      title: page.host.strings.t("tip")
      meta: page.host.worst.gauges.length > 0 ? page.host.summary.replace(/\n/g, "  ·  ").replace(/ {2}(?=\d)/g, " ") : page.host.strings.t("normal")
    }

    Item {
      width: parent.width
      height: (page.rowHeight + page.gap) * (page.plan.rows - 1) + page.lastHeight

      Repeater {
        model: page.plan.cards

        Box {
          id: card
          required property var modelData
          readonly property bool upright: modelData.columns === 1
          place: modelData
          title: page.host.strings.t("section." + modelData.title)

          Repeater {
            model: card.modelData.dials

            Dial {
              required property string modelData
              required property int index
              readonly property var host: page.host
              readonly property var gauge: host.gauge(modelData === "net" ? "net.down" : modelData)
              readonly property var value: host.readings[gauge.id]
              readonly property var up: host.gauge("net.up")

              // One below the other, they line up with the rows beside them.
              x: card.upright ? 0 : page.cell * index
              y: page.inset + (card.upright ? (page.rowHeight + page.gap) * index : 0)
              width: page.cell
              name: host.gaugeName(modelData, gauge)
              missing: typeof value !== "number"
              // Memory in use says more as an amount.
              written: Model.parts(gauge.kind, value, gauge.id === "memory.usage" ? host.texts[gauge.id] : "")
              fraction: host.shareOf(gauge)
              tint: host.levelColor(Model.severity(host.config, gauge, value))

              paired: modelData === "net"
              secondWritten: paired ? Model.parts(up.kind, host.readings[up.id]) : ({ number: "", unit: "" })
              secondFraction: paired ? host.shareOf(up) : 0
            }
          }
        }
      }

      Box {
        place: page.plan.cores
        title: page.host.strings.t("section.cores")

        Cores {
          x: page.margin
          y: page.inset
          width: parent.width - page.margin * 2
          height: Style.space(36)
          spacing: Style.space(3)
          values: Array.isArray(page.host.readings["cpu.cores"]) ? page.host.readings["cpu.cores"] : []
          color: page.foreground
        }
      }

      Box {
        visible: page.claude !== null
        place: page.plan.claude || page.plan.cores
        title: "Claude"

        Column {
          x: page.margin
          y: page.inset
          width: parent.width - page.margin * 2
          spacing: Style.space(8)

          Repeater {
            model: page.claude ? page.claude.limits : []

            Item {
              id: limit
              required property var modelData
              readonly property real share: (modelData.percent || 0) / 100
              width: parent.width
              height: Style.space(14)
              opacity: page.claude && page.claude.stale ? 0.5 : 1

              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: limit.modelData.name || page.host.strings.t("claude.weekly")
                color: page.dim
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
              Rectangle {
                x: Style.space(58)
                width: parent.width - x - Style.space(40)
                height: Style.space(4)
                radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                color: Util.alpha(page.foreground, 0.12)
                Rectangle {
                  visible: limit.share > 0
                  width: Math.max(height, parent.width * limit.share)
                  height: parent.height
                  radius: parent.radius
                  color: limit.share >= 0.9 ? Commons.Color.warning : page.foreground
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: limit.modelData.percent === null ? "–" : Math.round(limit.modelData.percent) + "%"
                color: page.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }
            }
          }
        }
      }
    }
  }
}
