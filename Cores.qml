import QtQuick
import qs.Commons
import qs.Commons as Commons

// One bar per processor thread.
Row {
  id: cores

  property var values: []
  property color color: "white"
  readonly property real each: values.length > 0 ? (width - spacing * (values.length - 1)) / values.length : 0

  Repeater {
    model: cores.values.length

    Rectangle {
      required property int index
      readonly property real share: Math.max(0, Math.min(1, (Number(cores.values[index]) || 0) / 100))

      width: cores.each
      height: cores.height
      color: Util.alpha(Commons.Color.popups.text, 0.14)

      Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: parent.height * parent.share
        color: cores.color
        Behavior on height { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
      }
    }
  }
}
