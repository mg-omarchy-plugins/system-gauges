import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons

// One reading: a thin ring that fills clockwise from the bottom, the number and
// its unit inside, and the name below, in the panels' own sizes and greys. Only
// a reading that is too high has a color. Without one it stays, dimmed.
Item {
  id: dial

  property string name: ""
  property var written: ({ number: "", unit: "" })
  property real fraction: 0
  property var tint: ""
  property bool missing: false

  property bool paired: false
  property var secondWritten: ({ number: "", unit: "" })
  property real secondFraction: 0

  readonly property color foreground: Commons.Color.popups.text
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property color color: tint || foreground
  readonly property real thickness: Style.space(4)

  property real shown: missing ? 0 : fraction
  property real secondShown: missing ? 0 : secondFraction
  Behavior on shown { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
  Behavior on secondShown { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }

  implicitHeight: ring.height + Style.space(6) + label.implicitHeight
  opacity: missing ? 0.45 : 1

  component Arc: ShapePath {
    property real from: 0
    property real share: 0
    property color paint: "white"
    fillColor: "transparent"
    strokeColor: share > 0.004 ? paint : "transparent"
    strokeWidth: dial.thickness
    capStyle: ShapePath.RoundCap
    PathAngleArc {
      centerX: ring.width / 2; centerY: ring.height / 2
      radiusX: (ring.width - dial.thickness) / 2; radiusY: radiusX
      startAngle: 90 + 360 * from; sweepAngle: 360 * share
    }
  }

  Shape {
    id: ring
    width: Style.space(66)
    height: width
    anchors.horizontalCenter: parent.horizontalCenter
    preferredRendererType: Shape.CurveRenderer

    Arc { share: 1; paint: Util.alpha(dial.foreground, 0.12) }
    Arc {
      from: Math.min(1, dial.shown)
      share: dial.paired ? Math.min(1 - from, dial.secondShown) : 0
      paint: dial.dim
    }
    Arc { share: Math.min(1, dial.shown); paint: dial.color }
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
    spacing: -Style.space(2)
    Line { text: dial.written.number; color: dial.color; font.pixelSize: Style.font.heading; font.bold: true }
    Line { visible: text !== ""; text: dial.written.unit; color: dial.dim; font.pixelSize: Style.font.caption }
  }

  Column {
    readonly property bool alike: dial.written.unit === dial.secondWritten.unit
    visible: dial.paired
    anchors.centerIn: ring
    spacing: -Style.space(1)
    Line { text: "↓" + dial.written.number; font.pixelSize: Style.font.bodySmall; font.bold: true }
    Line { text: "↑" + dial.secondWritten.number; font.pixelSize: Style.font.bodySmall; font.bold: true }
    // The two can be in different units; then their first letters tell.
    Line { text: parent.alike ? dial.written.unit : dial.written.unit.charAt(0) + " / " + dial.secondWritten.unit.charAt(0); color: dial.dim; font.pixelSize: Style.font.caption - 2 }
  }

  Line {
    id: label
    anchors.top: ring.bottom
    anchors.topMargin: Style.space(6)
    width: Math.min(implicitWidth, parent.width)
    elide: Text.ElideRight
    text: dial.name
    color: dial.dim
    font.pixelSize: Style.font.bodySmall
  }
}
