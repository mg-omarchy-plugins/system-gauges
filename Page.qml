import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "."
import "Model.js" as Model

// Every gauge at once, to be read from across the desk: large dials in boxes on
// a grid, without headings, so each dial says of what it is. Each group has its
// own color; what is too high shows in the number. Drawn 640 high, on which all
// sizes here are based, and enlarged to the room it is given.
Item {
  id: page

  // Whether anyone can see it. Nothing moves while not.
  property bool live: true
  property bool counted: false
  function count(on) {
    if (counted === on) return
    counted = on
    Gauges.viewers += on ? 1 : -1
  }
  onLiveChanged: count(live)
  Component.onCompleted: count(live)
  Component.onDestruction: count(false)

  readonly property color foreground: Commons.Color.popups.text
  readonly property var colors: ({ cpu: "#00ff00", gpu: "#ffaa00", memory: "#3daee9", disk: "#3465ec", net: "#e632dc", fan: "#e63232" })
  readonly property var plan: Model.layout(Gauges.catalog, limited)
  readonly property int glide: live ? Gauges.config.interval : 0
  readonly property int gap: 8
  readonly property real cell: (board.width - gap * (plan.gaps + 2)) / plan.columns
  readonly property real rowHeight: (board.height - gap * (plan.rows + 1)) / plan.rows

  // Claude's weekly limits. Omarchy's agents panel keeps this file; only the
  // limits are used.
  property var claude: null
  readonly property bool limited: claude !== null
  FileView {
    id: usage
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/agents/usage/claude.json"
    printErrors: false
    onLoaded: page.claude = Model.claudeLimits(text(), Date.now())
    onLoadFailed: page.claude = null
  }
  Timer {
    interval: 30000
    repeat: true
    triggeredOnStart: true
    running: page.live
    onTriggered: usage.reload()
  }

  component Box: Rectangle {
    property var place: ({ card: 0, column: 0, columns: 1, row: 0, rows: 1 })

    x: page.gap * (place.card + 1) + page.cell * place.column
    y: page.gap * (place.row + 1) + page.rowHeight * place.row
    width: page.cell * place.columns + page.gap * (place.gaps || 0)
    height: page.rowHeight * place.rows + page.gap * (place.rows - 1)
    color: "transparent"
    radius: Style.cornerRadius
    border.width: 1
    border.color: Util.alpha(page.foreground, 0.3)
  }

  component Words: Text {
    textFormat: Text.PlainText
    color: page.foreground
    font.family: Style.font.family
    font.pixelSize: 18
  }

  // A share of something, filling from the bottom or the left.
  component Bar: Rectangle {
    id: bar
    property real share: 0
    property bool upright: false
    property color paint: "white"
    color: Util.alpha(page.foreground, 0.14)
    Rectangle {
      anchors { left: parent.left; bottom: parent.bottom }
      width: bar.upright ? parent.width : parent.width * bar.share
      height: bar.upright ? parent.height * bar.share : parent.height
      color: bar.paint
    }
  }

  Item {
    id: board
    scale: Math.min(page.height / 640, page.width / 900) || 1
    transformOrigin: Item.TopLeft
    width: page.width / scale
    height: page.height / scale

    Repeater {
      model: page.plan.cards

      Box {
        id: card
        required property var modelData
        readonly property bool upright: modelData.columns === 1
        place: modelData

        Repeater {
          model: card.modelData.dials

          Dial {
            required property string modelData
            required property int index

            x: card.upright ? 0 : page.cell * index
            y: 8 + (card.upright ? (page.rowHeight + page.gap) * index : 0)
            width: page.cell
            size: Math.min(width - 16, page.rowHeight - 40)
            key: modelData
            glide: page.glide
            ringColor: page.colors[gauge.group] || foreground
          }
        }
      }
    }

    // One bar for each processor thread.
    Box {
      id: cores
      readonly property var values: Array.isArray(Gauges.readings["cpu.cores"]) ? Gauges.readings["cpu.cores"] : []
      place: page.plan.cores

      Row {
        id: threads
        anchors { fill: parent; margins: 9 }
        spacing: 4

        Repeater {
          model: cores.values.length

          Bar {
            required property int index
            upright: true
            width: (threads.width - threads.spacing * (cores.values.length - 1)) / cores.values.length
            height: threads.height
            paint: page.colors.cpu
            share: Math.max(0, Math.min(1, (Number(cores.values[index]) || 0) / 100))
            Behavior on share { enabled: page.glide > 0; NumberAnimation { duration: Style.duration(page.glide) } }
          }
        }
      }
    }

    Box {
      visible: page.limited
      place: page.plan.claude || page.plan.cores

      Column {
        id: limits
        anchors { fill: parent; margins: 9 }
        spacing: 14
        opacity: page.claude && page.claude.stale ? 0.5 : 1

        Repeater {
          model: page.claude ? page.claude.limits : []

          Item {
            id: limit
            required property var modelData
            width: limits.width
            height: (limits.height - limits.spacing) / 2

            Words { text: Gauges.strings.t("claude.limit").arg(limit.modelData.name || Gauges.strings.t("claude.weekly")) }
            Words {
              anchors.right: parent.right
              text: limit.modelData.percent === null ? "–" : Math.round(limit.modelData.percent) + "%"
              font.bold: true
            }
            Bar {
              anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
              height: parent.height - 28
              share: (limit.modelData.percent || 0) / 100
              paint: share >= 0.9 ? Commons.Color.warning : Commons.Color.accent
            }
          }
        }
      }
    }
  }
}
