import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// mumle's dictation state on screen: a pill while it records and works, and a card with the
// text when there's no window to type it into. It follows `mumle watch`, which prints the
// daemon's events as JSON lines and reconnects when the daemon restarts.
Item {
  id: root
  visible: false

  property var shell: null

  // offline, idle, recording, loading, transcribing or cleaning.
  property string phase: "offline"
  // Whether the daemon has a model server running, and so holds GPU memory.
  property bool loaded: false
  // This recording's latest input levels, oldest first, and how many have come, for the waveform.
  property var levels: []
  property int received: 0
  // After a dictation the pill can show a short line for a moment: "nothing" when nothing was
  // heard, "error" with the daemon's message.
  property string noticeKind: ""
  property string noticeMessage: ""
  property string cardText: ""
  property bool cardOpen: false

  readonly property bool recording: phase === "recording"
  readonly property bool working: phase === "transcribing" || phase === "cleaning"
  readonly property bool pillShown: recording || working || phase === "loading" || noticeKind !== ""
  readonly property string pillMessage: {
    if (root.phase === "loading") return strings.t("loading")
    if (root.noticeKind === "nothing") return strings.t("nothingHeard")
    return root.noticeMessage
  }
  readonly property int bottomMargin: Style.space(67)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function handle(line) {
    var e
    try { e = JSON.parse(line) } catch (err) { return }
    if (!e || typeof e !== "object" || typeof e.event !== "string") return
    if (e.event === "state") {
      root.phase = String(e.state || "").slice(0, 20)
      root.loaded = e.loaded === true
      if (root.recording) {
        root.levels = []
        root.received = 0
        root.noticeKind = ""
        root.cardOpen = false
      }
    } else if (e.event === "level") {
      var v = Number(e.level)
      // More than the waveform shows, and few enough to copy each time.
      var kept = root.levels.slice(-199)
      kept.push(isFinite(v) ? Math.max(0, Math.min(1, v)) : 0)
      root.levels = kept
      root.received++
    } else if (e.event === "result") {
      if (e.output === "card" && typeof e.text === "string" && e.text !== "") {
        root.cardText = e.text.slice(0, 20000)
        root.cardOpen = true
      }
    } else if (e.event === "empty") {
      root.notice("nothing", "")
    } else if (e.event === "error") {
      root.notice("error", String(e.message || "").slice(0, 300))
    }
  }

  function notice(kind, message) {
    root.noticeKind = kind
    root.noticeMessage = message
    noticeTimer.interval = kind === "error" ? 6000 : 1500
    noticeTimer.restart()
  }

  function copyCard() {
    Quickshell.execDetached(["wl-copy", "--", root.cardText])
    root.cardOpen = false
  }

  onCardOpenChanged: if (cardOpen) Qt.callLater(function() { card.takeFocus() })

  Timer {
    id: noticeTimer
    onTriggered: root.noticeKind = ""
  }

  Process {
    id: watcher
    command: ["mumle", "watch"]
    running: true
    stdout: SplitParser { onRead: function(line) { root.handle(line) } }
    onExited: {
      root.phase = "offline"
      root.loaded = false
      restartTimer.start()
    }
  }

  // `mumle watch` only ends when it's missing or broken, so try again now and then.
  Timer {
    id: restartTimer
    interval: 10000
    onTriggered: watcher.running = true
  }

  ShellIpc {
    target: "mumle"
    function copy(): string { if (root.cardOpen) root.copyCard(); return "ok" }
    function dismiss(): string { root.cardOpen = false; return "ok" }
    function state(): string { return root.cardOpen ? "card" : root.phase }
  }

  // No keyboard focus and no input region, so the pill never gets in the way.
  OverlayWindow {
    id: pillWindow
    shown: root.pillShown && !root.cardOpen
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "mumle-pill"
    mask: Region {}

    Pill {
      width: implicitWidth
      height: implicitHeight
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: root.bottomMargin
      recording: root.recording
      working: root.working
      levels: root.levels
      received: root.received
      message: root.pillMessage
      alert: root.noticeKind === "error"
      animate: pillWindow.visible
    }
  }

  OverlayWindow {
    id: cardWindow
    shown: root.cardOpen
    WlrLayershell.namespace: "mumle-card"

    // A click beside the card dismisses it.
    MouseArea {
      anchors.fill: parent
      onClicked: root.cardOpen = false
    }

    Card {
      id: card
      width: Math.min(implicitWidth, parent.width - Style.space(32))
      height: implicitHeight
      maxTextHeight: Math.round(cardWindow.height * 0.4)
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: root.bottomMargin
      text: root.cardText
      opacity: root.cardOpen ? 1 : 0
      scale: root.cardOpen ? 1 : 0.97
      Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      Behavior on scale {
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      onCopyRequested: root.copyCard()
      onDismissRequested: root.cardOpen = false
    }
  }
}
