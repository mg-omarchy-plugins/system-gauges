import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import "."
import "Model.js" as Model

// One reading: a ring that fills clockwise from the bottom, the number and its
// unit inside, and the name below. A number that is too high turns amber or
// red. Without a reading it stays, dimmed. "net" is down and up in one.
Item {
  id: dial

  property string key: ""
  property real size: 110
  property color ringColor: foreground
  // Milliseconds from one reading to the next. Each move takes all of it, at one
  // speed, so the ring keeps gliding and arrives as the next reading does.
  property int glide: 0

  readonly property color foreground: Commons.Color.popups.text
  readonly property color upload: "#ff8cfa"

  readonly property bool paired: key === "net"
  readonly property var gauge: Gauges.gauge(paired ? "net.down" : key)
  readonly property var second: Gauges.gauge("net.up")
  // What the number says now, on its way to the reading the ring is gliding to.
  readonly property var value: Gauges.counted[gauge.id]
  readonly property bool missing: typeof value !== "number"

  // Memory in use says more as an amount.
  readonly property var written: Model.parts(gauge.kind, value, key === "memory.usage" ? Gauges.countedTexts[key] : "")
  readonly property var secondWritten: Model.parts(second.kind, Gauges.counted[second.id])

  property real shown: Gauges.shareOf(gauge)
  property real secondShown: paired ? Gauges.shareOf(second) : 0
  Behavior on shown { enabled: dial.glide > 0; NumberAnimation { duration: Style.duration(dial.glide) } }
  Behavior on secondShown { enabled: dial.glide > 0; NumberAnimation { duration: Style.duration(dial.glide) } }

  opacity: missing ? 0.45 : 1

  component Arc: ShapePath {
    property real from: 0
    property real share: 0
    property color paint: "white"
    fillColor: "transparent"
    strokeColor: share > 0.004 ? paint : "transparent"
    strokeWidth: 11
    capStyle: ShapePath.RoundCap
    PathAngleArc {
      centerX: ring.width / 2; centerY: ring.height / 2
      radiusX: (ring.width - 11) / 2; radiusY: radiusX
      startAngle: 90 + 360 * from; sweepAngle: 360 * share
    }
  }

  Shape {
    id: ring
    width: dial.size
    height: width
    anchors.horizontalCenter: parent.horizontalCenter
    preferredRendererType: Shape.CurveRenderer

    Arc { share: 1; paint: Util.alpha(dial.foreground, 0.12) }
    Arc { from: Math.min(1, dial.shown); share: Math.min(1 - from, dial.secondShown); paint: dial.upload }
    Arc { share: Math.min(1, dial.shown); paint: dial.ringColor }
  }

  component Line: Text {
    anchors.horizontalCenter: parent.horizontalCenter
    textFormat: Text.PlainText
    color: dial.foreground
    font.family: Style.font.family
  }

  Column {
    visible: !dial.paired
    anchors.centerIn: ring
    spacing: -2
    Line {
      text: dial.written.number
      color: Gauges.colorOf(Model.severity(Gauges.config, dial.gauge, dial.value)) || dial.foreground
      font { pixelSize: text.length > 3 ? 30 : 36; bold: true }
    }
    Line { visible: text !== ""; text: dial.written.unit; font.pixelSize: 16 }
  }

  Column {
    readonly property bool alike: dial.written.unit === dial.secondWritten.unit
    visible: dial.paired
    anchors.centerIn: ring
    spacing: -1
    Line { text: "↓" + dial.written.number; color: dial.ringColor; font { pixelSize: 23; bold: true } }
    Line { text: "↑" + dial.secondWritten.number; color: dial.upload; font { pixelSize: 23; bold: true } }
    // The two can be in different units; then their first letters tell.
    Line { text: parent.alike ? dial.written.unit : dial.written.unit.charAt(0) + " / " + dial.secondWritten.unit.charAt(0); font.pixelSize: 14 }
  }

  Line {
    anchors { top: ring.bottom; topMargin: 3 }
    width: Math.min(implicitWidth, parent.width)
    elide: Text.ElideRight
    text: dial.paired ? Gauges.strings.t("gauge.net") : Gauges.nameOf(dial.gauge)
    font.pixelSize: 18
  }
}
