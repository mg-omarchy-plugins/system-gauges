import QtQuick
import qs.Commons
import qs.Ui
import "."
import "Model.js" as Model

// A round gauge, which turns amber or red with the worst reading and
// opens the page with all of them.
BarWidget {
  id: root
  moduleName: "mg.system-gauges"

  Component.onCompleted: Gauges.users++
  Component.onDestruction: Gauges.users--

  // ---- the page, opened by the shell through open, close and opened

  readonly property bool opened: panel.open
  property bool popoutSwitchClosing: false

  function open() {
    panel.ensureContent()
    panel.open = true
  }
  function close() { panel.open = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  // As large as on the screen it was drawn for, unless there is less room.
  KeyboardPanel {
    id: panel
    anchorItem: root
    bar: root.bar
    owner: root
    focusTarget: loadedContent
    padding: 0
    contentWidth: fittedContentWidth(960 + verticalContentInset)
    contentHeight: fittedContentHeight(640)
    content: Component {
      PanelKeyCatcher {
        anchors.fill: parent
        onCloseRequested: root.close()
        Page { anchors.fill: parent; live: root.opened }
      }
    }
  }

  // ---- the bar

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    labelVisible: false
    fixedWidth: root.vertical ? root.barSize : circle.width + Style.space(8)
    fixedHeight: root.vertical ? circle.height + Style.space(8) : root.barSize
    tooltipText: Gauges.worst.gauges.map(function(gauge) {
      return Gauges.nameOf(gauge) + "  " + Model.format(gauge.kind, Gauges.readings[gauge.id])
    }).join("\n") || Gauges.strings.t("tip")
    onTooltipTextChanged: if (tooltipHovered && root.bar) root.bar.showTooltip(button, tooltipText)
    onPressed: root.opened ? root.close() : root.open()

    // The glyph is a circle itself, larger here than the icons beside it.
    OpticalGlyph {
      id: circle
      anchors.centerIn: parent
      width: Math.min(root.barSize - Style.space(6), Style.space(20))
      height: width
      scale: button.pressScale
      text: "\u{F029A}"
      fontFamily: button.fontFamily
      fontSize: width
      paintedSize: width
      color: Gauges.colorOf(Gauges.worst.level) || button.foreground
    }
  }
}
