import QtQuick
import qs.Commons

// One thin bar per processor thread.
Row {
  id: cores

  property var values: []
  property color color: "white"
  property color foreground: "white"

  spacing: 1

  Repeater {
    model: cores.values.length

    Rectangle {
      required property int index
      readonly property real share: Math.max(0, Math.min(1, (Number(cores.values[index]) || 0) / 100))

      width: 2
      height: cores.height
      color: Util.alpha(cores.foreground, 0.12)

      Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: Math.max(1, parent.height * parent.share)
        color: cores.color
        Behavior on height { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
      }
    }
  }
}
