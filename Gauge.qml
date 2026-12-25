import QtQuick
import QtQuick.Shapes
import qs.Commons

// A thin ring that fills clockwise from the bottom, with room for a short number.
Item {
  id: gauge

  property real fraction: 0
  property color color: "white"
  property color foreground: "white"
  property string number: ""
  property real thickness: Math.max(2, Math.round(width / 9))

  property real shown: fraction
  Behavior on shown { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
  Behavior on color { ColorAnimation { duration: Style.duration(300) } }

  height: width

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      fillColor: "transparent"
      strokeColor: Util.alpha(gauge.foreground, 0.16)
      strokeWidth: gauge.thickness
      PathAngleArc {
        centerX: gauge.width / 2; centerY: gauge.height / 2
        radiusX: (gauge.width - gauge.thickness) / 2; radiusY: radiusX
        startAngle: 0; sweepAngle: 360
      }
    }
    ShapePath {
      fillColor: "transparent"
      strokeColor: gauge.shown > 0.004 ? gauge.color : "transparent"
      strokeWidth: gauge.thickness
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: gauge.width / 2; centerY: gauge.height / 2
        radiusX: (gauge.width - gauge.thickness) / 2; radiusY: radiusX
        startAngle: 90; sweepAngle: 360 * Math.min(1, gauge.shown)
      }
    }
  }

  Text {
    visible: text !== ""
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: gauge.number
    color: gauge.foreground
    font.family: Style.font.family
    font.pixelSize: Math.max(6, Math.round(gauge.width * (text.length > 2 ? 0.32 : 0.42)))
  }
}
