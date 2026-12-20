import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

// A microphone in the bar, red while mumle records. A click opens how each app's dictations are
// written. The daemon's state comes from the plugin's own service, which follows `mumle watch`.
BarWidget {
  id: root
  moduleName: "elliot.mumle"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  // The shape `omarchy-shell shell toggle elliot.mumle` looks for, so a key can open the panel.
  readonly property bool opened: popupOpen
  function open() { popupOpen = true }
  function close() { popupOpen = false }

  readonly property var service: bar && bar.shell && typeof bar.shell.serviceFor === "function"
    ? bar.shell.serviceFor("elliot.mumle") : null

  // A bar that hands its widgets no service gets the state from a `mumle watch` of the widget's own.
  property string ownPhase: "offline"
  property bool ownLoaded: false

  readonly property string phase: service ? String(service.phase || "offline") : ownPhase
  readonly property bool loaded: service ? service.loaded === true : ownLoaded
  readonly property bool recording: phase === "recording"
  readonly property string status: {
    if (root.phase === "recording") return strings.t("status.recording")
    if (root.phase === "loading" || root.phase === "transcribing" || root.phase === "cleaning") return strings.t("status.working")
    if (root.phase === "idle") return root.loaded ? strings.t("status.loaded") : strings.t("status.unloaded")
    return strings.t("status.offline")
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function handle(line) {
    var e
    try { e = JSON.parse(line) } catch (err) { return }
    if (!e || typeof e !== "object" || e.event !== "state") return
    root.ownPhase = String(e.state || "").slice(0, 20)
    root.ownLoaded = e.loaded === true
  }

  // The service can turn up a moment after the widget, so the widget waits a little before
  // starting its own.
  function syncWatcher() {
    if (root.service) {
      watchTimer.stop()
      watcher.running = false
    } else if (!watcher.running && !watchTimer.running) {
      watchTimer.interval = 3000
      watchTimer.start()
    }
  }

  onServiceChanged: syncWatcher()
  Component.onCompleted: syncWatcher()

  Process {
    id: watcher
    command: ["mumle", "watch"]
    stdout: SplitParser { onRead: function(line) { root.handle(line) } }
    onExited: {
      root.ownPhase = "offline"
      root.ownLoaded = false
      // `mumle watch` only ends when it's missing or broken, so try again now and then.
      if (!root.service) {
        watchTimer.interval = 10000
        watchTimer.start()
      }
    }
  }

  Timer {
    id: watchTimer
    onTriggered: if (!root.service) watcher.running = true
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // md-microphone
    text: "\u{F036C}"
    active: root.recording
    tooltipText: root.status
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
    }
  }

  // A keyboard panel rather than a popup card, so the Instructions field takes typing. Its content
  // is built the first time it opens.
  KeyboardPanel {
    id: panel
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      implicitHeight: styles.implicitHeight + styles.overflow
      blocked: styles.editing
      onCloseRequested: root.close()

      Styles {
        id: styles
        width: parent.width
        height: implicitHeight
        status: root.status
        statusAlert: root.recording
        shown: root.popupOpen
        live: panel.visible
        doneEditing: function() { keys.forceActiveFocus() }
        maxListHeight: panel.availableCardHeight > 0
          ? Math.max(Style.space(120), panel.availableCardHeight - panel.verticalContentInset - Style.space(90))
          : Style.space(420)
      }
    }
  }
}
