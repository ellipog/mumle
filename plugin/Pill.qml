import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A waveform of the input level while recording, frozen with a shimmer running across it while
// the models work, or a short line of text.
BorderSurface {
  id: pill

  property bool recording: false
  property bool working: false
  // The input levels so far, 0 to 1, oldest first. A new one comes about every 50 ms.
  property var levels: []
  property string message: ""
  property bool alert: false
  // Whether animations may run: only while the pill is on screen.
  property bool animate: true
  // Where the shimmer is across the waveform, from 0 to 1, or -1 for none.
  property real sweep: -1
  // How far the bars still have to slide left since the newest level came in.
  property real shift: 0

  readonly property int pad: Style.space(14)
  readonly property int gap: Style.space(12)
  readonly property int waveWidth: Style.space(320)
  readonly property int waveHeight: Style.space(28)
  readonly property int barWidth: Math.max(2, Style.space(3))
  readonly property int step: barWidth + Math.max(2, Style.space(3))
  // One more than fits, so the newest can slide in from the right.
  readonly property int bars: Math.floor(waveWidth / step) + 1
  readonly property int maxTextWidth: Style.space(420)
  readonly property bool showsWave: recording || working

  implicitWidth: borderLeft + pad + row.implicitWidth + pad + borderRight
  implicitHeight: borderTop + pad + Math.max(waveHeight, Style.font.display) + pad + borderBottom
  color: Util.alpha(Commons.Color.background, 0.97)
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
  radius: Style.cornerRadius

  // The daemon sends the square root of the loudness, which flattens speech into a wall; the
  // waveform draws the loudness itself, scaled to the loudest so far so any mic fills it.
  readonly property real loudest: {
    var top = 0.3
    for (var i = 0; i < pill.levels.length; i++) {
      var v = Number(pill.levels[i]) || 0
      top = Math.max(top, v * v)
    }
    return top
  }

  // Bar `i`'s height, from 0 to 1; bar 0 is the oldest.
  function levelAt(i) {
    var n = pill.levels.length - pill.bars + i
    if (n < 0) return 0
    var v = Number(pill.levels[n]) || 0
    return Math.max(0, Math.min(1, (v * v / pill.loudest - 0.05) / 0.95))
  }

  onLevelsChanged: {
    if (!pill.recording || !pill.animate) {
      pill.shift = 0
      return
    }
    pill.shift = pill.step
    sliding.restart()
  }

  NumberAnimation {
    id: sliding
    target: pill
    property: "shift"
    to: 0
    // As long as a level lasts, so the bars move without stopping. Constant motion, so linear.
    duration: Style.duration(50)
  }

  NumberAnimation on sweep {
    id: sweeping
    running: pill.working && pill.animate && Style.duration(1200) > 0
    from: -0.2
    to: 1.2
    duration: Style.duration(1200)
    loops: Animation.Infinite
    onRunningChanged: if (!running) pill.sweep = -1
  }

  Row {
    id: row
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: pill.borderLeft + pill.pad
    spacing: pill.gap

    Text {
      textFormat: Text.PlainText
      visible: pill.alert && !pill.showsWave
      anchors.verticalCenter: parent.verticalCenter
      // md-alert_circle_outline
      text: "\u{F05D6}"
      font.family: Style.font.family
      font.pixelSize: Style.font.display
      color: Commons.Color.urgent
    }

    Item {
      id: wave
      visible: pill.showsWave
      width: pill.waveWidth
      height: pill.waveHeight
      anchors.verticalCenter: parent.verticalCenter
      clip: true
      // The newest level is on the right in every language, like time on a chart.
      LayoutMirroring.enabled: false
      LayoutMirroring.childrenInherit: true

      Repeater {
        model: pill.bars

        Rectangle {
          required property int index
          readonly property real v: pill.levelAt(index)
          // Near 1 where the shimmer is.
          readonly property real lit: pill.sweep < 0 ? 0 : Math.max(0, 1 - Math.abs(index / (pill.bars - 1) - pill.sweep) / 0.12)

          x: wave.width - pill.barWidth - (pill.bars - 1 - index) * pill.step + pill.shift
          width: pill.barWidth
          height: Math.max(pill.barWidth, Math.round(v * wave.height))
          anchors.verticalCenter: parent.verticalCenter
          radius: width / 2
          color: Commons.Color.accent
          opacity: pill.working ? (pill.sweep < 0 ? 0.6 : 0.3 + 0.7 * lit) : 0.35 + 0.65 * v
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      visible: pill.message !== "" && !pill.showsWave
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
