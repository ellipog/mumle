import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The input level while recording, a sweep while the models work, or a short line of text.
BorderSurface {
  id: pill

  property bool recording: false
  property bool working: false
  property real level: 0
  property string message: ""
  property bool alert: false
  // Whether the sweep may run: only while the pill is on screen.
  property bool animate: true

  readonly property int pad: Style.space(14)
  readonly property int gap: Style.space(12)
  readonly property int barWidth: Style.space(120)
  readonly property int maxTextWidth: Style.space(420)
  readonly property bool showsBar: recording || working

  implicitWidth: borderLeft + pad + row.implicitWidth + pad + borderRight
  implicitHeight: borderTop + pad + Style.font.display + pad + borderBottom
  color: Util.alpha(Commons.Color.background, 0.97)
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
  radius: Style.cornerRadius

  Row {
    id: row
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: pill.borderLeft + pill.pad
    spacing: pill.gap

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      // md-alert_circle_outline, md-microphone
      text: pill.alert && !pill.showsBar ? "\u{F05D6}" : "\u{F036C}"
      font.family: Style.font.family
      font.pixelSize: Style.font.display
      color: pill.alert && !pill.showsBar
        ? Commons.Color.urgent
        : (pill.recording ? Commons.Color.accent : Commons.Color.popups.text)
    }

    Rectangle {
      id: track
      visible: pill.showsBar
      width: pill.barWidth
      height: Math.max(Style.space(6), Style.spacing.sm)
      anchors.verticalCenter: parent.verticalCenter
      color: Util.alpha(Commons.Color.popups.text, 0.25)
      clip: true

      Rectangle {
        visible: pill.recording
        // Anchored so a right-to-left layout fills from the right.
        anchors.left: parent.left
        height: parent.height
        width: parent.width * Math.max(0, Math.min(1, pill.level))
        color: Commons.Color.accent
        Behavior on width { NumberAnimation { duration: Style.duration(60); easing.type: Easing.OutCubic } }
      }

      Rectangle {
        id: sweep
        visible: pill.working
        // With animations off it fills the track and stays put.
        width: sweeping.running ? parent.width * 0.3 : parent.width
        height: parent.height
        color: Commons.Color.accent

        NumberAnimation on x {
          id: sweeping
          // Constant motion, so linear.
          running: pill.working && pill.animate && Style.duration(900) > 0
          from: -sweep.width
          to: track.width
          duration: Style.duration(900)
          loops: Animation.Infinite
          onRunningChanged: if (!running) sweep.x = 0
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      visible: pill.message !== "" && !pill.showsBar
      width: Math.min(Math.ceil(metrics.advanceWidth), pill.maxTextWidth)
      anchors.verticalCenter: parent.verticalCenter
      text: pill.message
      font: metrics.font
      color: Commons.Color.popups.text
      elide: Text.ElideRight
      maximumLineCount: 1
    }
  }

  TextMetrics {
    id: metrics
    font.family: Style.font.family
    font.bold: true
    font.pixelSize: Style.font.title
    text: pill.message
  }
}
