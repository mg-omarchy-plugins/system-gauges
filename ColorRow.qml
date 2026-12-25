import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// One of the three colors: the theme's as dots, any other as #rrggbb, and
// for a gauge's warnings, from which value.
Item {
  id: row

  property var host: null
  property string label: ""
  // The color in effect, and whether it was picked here rather than inherited.
  property string value: ""
  property bool own: false
  property bool leveled: false
  property real level: 0
  property string unit: ""

  signal picked(string color)
  signal levelPicked(var level)
  signal done()

  height: Style.space(26)

  Text {
    id: name
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(64)
    textFormat: Text.PlainText
    text: row.label
    elide: Text.ElideRight
    color: Commons.Color.popups.text
    opacity: 0.6
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
  }

  Row {
    id: dots
    anchors.left: name.right
    anchors.verticalCenter: parent.verticalCenter

    Repeater {
      model: row.host ? row.host.tokens : []

      Item {
        id: dot
        required property string modelData
        readonly property bool chosen: row.value !== "" && row.host.sameColor(row.value, modelData)
        width: Style.space(21)
        height: Style.space(22)

        Rectangle {
          anchors.centerIn: parent
          width: Style.space(18)
          height: width
          radius: width / 2
          color: "transparent"
          visible: dot.chosen || area.containsMouse
          border.width: 1
          // Fainter when the color comes from the set or the group.
          border.color: Util.alpha(Commons.Color.popups.text, dot.chosen && row.own ? 0.9 : 0.35)
        }
        Rectangle {
          anchors.centerIn: parent
          width: Style.space(12)
          height: width
          radius: width / 2
          color: row.host ? row.host.paint(dot.modelData) : "transparent"
        }
        MouseArea {
          id: area
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: row.picked(dot.chosen && row.own ? "" : dot.modelData)
        }
      }
    }
  }

  TextField {
    id: hex
    anchors.left: dots.right
    anchors.leftMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(78)
    height: Style.space(22)
    verticalPadding: 0
    horizontalPadding: Style.space(6)
    font.pixelSize: Style.font.bodySmall
    foreground: Commons.Color.popups.text
    placeholderText: "#rrggbb"
    maximumLength: 7
    readonly property string given: row.value.charAt(0) === "#" ? row.value : ""
    onGivenChanged: text = given
    Component.onCompleted: text = given
    onAccepted: {
      if (text === "" || Model.cleanColor(text)) row.picked(text)
      else text = given
      row.done()
    }
    Keys.onEscapePressed: { text = given; row.done() }
  }

  Row {
    visible: row.leveled
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(6)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: row.host ? row.host.strings.t("from") : ""
      color: Commons.Color.popups.text
      opacity: 0.45
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
    TextField {
      id: limit
      width: Style.space(44)
      height: Style.space(22)
      verticalPadding: 0
      horizontalPadding: Style.space(6)
      font.pixelSize: Style.font.bodySmall
      foreground: Commons.Color.popups.text
      placeholderText: row.host ? row.host.strings.t("off") : ""
      validator: DoubleValidator { bottom: 0; top: 99999; decimals: 1; notation: DoubleValidator.StandardNotation; locale: "C" }
      readonly property string given: row.level > 0 ? String(Math.round(row.level * 10) / 10) : ""
      onGivenChanged: text = given
      Component.onCompleted: text = given
      onAccepted: { row.levelPicked(text === "" ? 0 : Number(text)); row.done() }
      Keys.onEscapePressed: { text = given; row.done() }
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(40)
      textFormat: Text.PlainText
      text: row.unit
      color: Commons.Color.popups.text
      opacity: 0.45
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }
}
