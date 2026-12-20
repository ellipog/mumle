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
  // The latest input levels, 0 to 1, oldest first, and how many have come since recording
  // started. A new one comes about every 50 ms.
  property var levels: []
  property int received: 0
  property string message: ""
  property bool alert: false
  // Whether animations may run: only while the pill is on screen.
  property bool animate: true
  // Where the shimmer is across the waveform, from 0 to 1, or -1 for none.
  property real sweep: -1
  // Which level, counted from the first, is at the right edge. It moves every frame and keeps a
  // little behind the newest, so levels that come unevenly still scroll evenly.
  property real head: -1

  readonly property int pad: Style.space(14)
  readonly property int gap: Style.space(12)
  readonly property int waveWidth: Style.space(320)
  readonly property int waveHeight: Style.space(28)
  readonly property int barWidth: Math.max(2, Style.space(3))
  readonly property int step: barWidth + Math.max(2, Style.space(3))
  // Enough to fill the width, and one more sliding in from the right.
  readonly property int bars: Math.floor(waveWidth / step) + 2
  readonly property int newestWhole: Math.floor(head)
  readonly property bool scrolls: Style.duration(50) > 0
  readonly property int maxTextWidth: Style.space(420)
  readonly property bool showsWave: recording || working

  // The room's noise (a low level most of the time) and the loudest of the last few seconds, so
  // speech fills the waveform near the mic or across the room.
  readonly property var range: {
    var heard = []
    for (var i = 0; i < pill.levels.length; i++) if (pill.levels[i] > 0) heard.push(pill.levels[i])
    if (heard.length === 0) return { floor: 0, span: 1 }
    var sorted = heard.slice().sort(function(a, b) { return a - b })
    var floor = sorted[Math.floor(sorted.length * 0.2)]
    var top = 0
    for (var j = Math.max(0, heard.length - 100); j < heard.length; j++) top = Math.max(top, heard[j])
    return { floor: floor, span: Math.max(0.15, top - floor) }
  }

  implicitWidth: borderLeft + pad + row.implicitWidth + pad + borderRight
  implicitHeight: borderTop + pad + Math.max(waveHeight, Style.font.display) + pad + borderBottom
  color: Util.alpha(Commons.Color.background, 0.97)
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
  radius: Style.cornerRadius

  // Level `k`'s height, from 0 to 1, or -1 when it hasn't come yet.
  function heightOf(k) {
    if (k >= pill.received) return -1
    var n = k - (pill.received - pill.levels.length)
    if (n < 0) return 0
    var h = (pill.levels[n] - pill.range.floor - 0.03) / pill.range.span
    return Math.pow(Math.max(0, Math.min(1, h)), 0.75)
  }

  // When the newest level came, by Date.now(), and the time between levels, averaged.
  property real arrivedAt: 0
  property real interval: 50

  function advance(dt) {
    var newest = pill.received - 1
    if (newest < 0) return
    // While recording it stays two levels behind; afterwards it catches up.
    var lag = pill.recording ? 2 : 0
    if (pill.head < 0 || newest - pill.head > 8) {
      pill.head = Math.max(0, newest - lag)
      return
    }
    // It runs at the pace levels come, nudged toward where it should be. Where the newest level
    // has got to counts the time since it came, so the nudge doesn't jump with each arrival.
    var since = pill.recording ? Math.min(1.5, (Date.now() - pill.arrivedAt) / pill.interval) : 0
    var behind = newest + since - lag - pill.head
    var speed = 1000 / pill.interval * (1 + Math.max(-0.5, Math.min(0.5, 0.5 * behind)))
    pill.head = Math.min(newest, pill.head + speed * dt)
  }

  onReceivedChanged: {
    var t = Date.now()
    if (pill.received === 0) {
      pill.head = -1
      pill.interval = 50
    } else {
      if (pill.received > 1) pill.interval = Math.max(20, Math.min(150, pill.interval * 0.9 + (t - pill.arrivedAt) * 0.1))
      if (!pill.scrolls) pill.head = pill.received - 1
    }
    pill.arrivedAt = t
  }

  // Constant motion, so linear: the same distance each frame.
  FrameAnimation {
    running: pill.animate && pill.scrolls && pill.received > 0 && (pill.recording || pill.head < pill.received - 1)
    onTriggered: pill.advance(Math.min(frameTime, 0.1))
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

      // Only this moves each frame; the bars in it change when a level scrolls past whole.
      Item {
        id: strip
        width: wave.width
        height: wave.height
        x: -(pill.head - pill.newestWhole) * pill.step

        Repeater {
          model: pill.bars

          Rectangle {
            required property int index
            readonly property real h: pill.heightOf(pill.newestWhole - (pill.bars - 2) + index)
            // Near 1 where the shimmer is.
            readonly property real lit: pill.sweep < 0 ? 0 : Math.max(0, 1 - Math.abs(index / (pill.bars - 1) - pill.sweep) / 0.12)

            visible: h >= 0
            x: wave.width - pill.barWidth - (pill.bars - 2 - index) * pill.step
            width: pill.barWidth
            height: Math.max(pill.barWidth, Math.round(h * wave.height))
            anchors.verticalCenter: parent.verticalCenter
            radius: width / 2
            color: Commons.Color.accent
            opacity: pill.working ? (pill.sweep < 0 ? 0.6 : 0.3 + 0.7 * lit) : 0.35 + 0.65 * h
          }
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
