import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The dictated text with Copy and Dismiss. Enter or Ctrl+C copies it, Escape dismisses it.
BorderSurface {
  id: card

  property string text: ""
  property int maxTextHeight: Style.space(320)

  signal copyRequested()
  signal dismissRequested()

  function takeFocus() { keyCatcher.forceActiveFocus() }

  readonly property int pad: Style.space(14)
  readonly property int gap: Style.space(12)

  implicitWidth: Style.space(480)
  implicitHeight: borderTop + pad + scroller.height + gap + buttons.implicitHeight + pad + borderBottom
  color: Util.alpha(Commons.Color.background, 0.97)
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
  radius: Style.cornerRadius

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // Clicks on the card stay on it rather than reaching what's behind it.
  MouseArea { anchors.fill: parent; onClicked: {} }

  Item {
    id: keyCatcher
    anchors.fill: parent
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) {
        card.dismissRequested()
        event.accepted = true
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
          || (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier))) {
        card.copyRequested()
        event.accepted = true
      }
    }
  }

  Flickable {
    id: scroller
    x: card.borderLeft + card.pad
    y: card.borderTop + card.pad
    width: card.width - card.borderLeft - card.borderRight - card.pad * 2
    height: Math.min(body.implicitHeight, card.maxTextHeight)
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Text {
      id: body
      width: scroller.width
      textFormat: Text.PlainText
      text: card.text
      wrapMode: Text.Wrap
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.title
    }
  }

  Row {
    id: buttons
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.rightMargin: card.borderRight + card.pad
    anchors.bottomMargin: card.borderBottom + card.pad
    spacing: Style.spacing.controlGap

    Button {
      text: strings.t("dismiss")
      bordered: true
      onClicked: card.dismissRequested()
    }
    Button {
      text: strings.t("copy")
      bordered: true
      selected: true
      onClicked: card.copyRequested()
    }
  }
}
