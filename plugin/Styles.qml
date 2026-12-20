import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What the bar widget's popup holds: mumle's state, and the style each app's dictations are
// written in, kept in styles.json for the daemon to read. The apps are the ones with a window
// open and the ones the file already names.
Item {
  id: root

  property string status: ""
  property bool statusAlert: false
  // Whether the popup is open. Each time it opens, the windows and the file are read again.
  property bool shown: false
  // Whether the popup is on screen, fading out included. The app list is only kept while it is.
  property bool live: false
  property string path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/mumle/styles.json"
  property int maxListHeight: Style.space(420)
  // Whether an Instructions field has the keyboard, so the panel leaves its keys alone.
  property bool editing: false
  // Called when Return or Escape leaves an Instructions field, to give the keyboard back.
  property var doneEditing: null

  // How far an open dropdown's list reaches below the bottom. The popup grows by this, or the
  // list would be cut off at its edge.
  property real overflow: 0
  property Item openDropdown: null

  // The file as last read: "loading", "ok", "missing" (no file yet, so it starts empty) or
  // "invalid" (it doesn't parse or can't be read), which is never written over.
  property string fileState: "loading"
  property var doc: ({})
  readonly property bool writable: fileState === "ok" || fileState === "missing"
  readonly property var fileApps: isObject(doc.apps) ? doc.apps : ({})

  readonly property var styleIds: ["default", "casual", "formal", "verbatim", "custom"]
  readonly property var styleOptions: styleIds.map(function(id) { return { value: id, label: strings.t("style." + id) } })

  readonly property int rowHeight: Style.space(30)
  readonly property int controlHeight: Style.space(26)
  readonly property int indent: Style.space(12)
  readonly property color dim: Qt.darker(Commons.Color.popups.text, 1.4)
  readonly property int dropdownWidth: {
    var widest = 0
    for (var i = 0; i < root.styleOptions.length; i++)
      widest = Math.max(widest, Math.ceil(metrics.advanceWidth(root.styleOptions[i].label)))
    return Math.max(Style.space(96), widest + Math.ceil(metrics.advanceWidth("󰅀"))
      + Style.spacing.controlPaddingX + Style.spacing.md + Style.spacing.controlGap
      + Style.normalBorderWidth * 2 + Style.space(4))
  }

  implicitHeight: column.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FontMetrics {
    id: metrics
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value)
  }

  // The classes of the open windows, as Hyprland names them, which is what the daemon looks up.
  readonly property var windowClasses: {
    if (!root.live) return []
    var out = []
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var ipc = list[i].lastIpcObject
      var cls = ipc && typeof ipc["class"] === "string" ? ipc["class"] : ""
      if (cls === "" && list[i].wayland) cls = String(list[i].wayland.appId || "")
      if (cls !== "" && cls.length <= 200 && out.indexOf(cls) === -1) out.push(cls)
    }
    return out
  }

  readonly property var apps: {
    if (!root.live) return []
    var classes = root.windowClasses.slice()
    for (var cls in root.fileApps)
      if (cls !== "" && cls.length <= 200 && classes.indexOf(cls) === -1) classes.push(cls)
    // Read so the names follow apps being installed or removed.
    var installed = DesktopEntries.applications.values.length
    var out = []
    for (var i = 0; i < classes.length && i < 200; i++) {
      var entry = installed > 0 ? DesktopEntries.heuristicLookup(classes[i]) : null
      var name = entry && entry.name ? String(entry.name).slice(0, 200) : classes[i]
      out.push({ cls: classes[i], name: name })
    }
    out.sort(function(a, b) { return a.name.localeCompare(b.name) || a.cls.localeCompare(b.cls) })
    return out
  }

  // The rows are rebuilt only when the apps change, not each time the file is written.
  readonly property string appsKey: JSON.stringify(apps)
  property var appList: []
  onAppsKeyChanged: appList = apps

  onShownChanged: {
    if (!shown) return
    Hyprland.refreshToplevels()
    file.reload()
  }

  function read(text) {
    var t = String(text || "")
    if (t.length > 1000000) {
      root.fileState = "invalid"
      return
    }
    if (t.trim() === "") {
      root.doc = ({})
      root.fileState = "ok"
      return
    }
    var parsed
    try { parsed = JSON.parse(t) } catch (e) {
      root.fileState = "invalid"
      return
    }
    if (!root.isObject(parsed) || (parsed.apps !== undefined && !root.isObject(parsed.apps))) {
      root.fileState = "invalid"
      return
    }
    root.doc = parsed
    root.fileState = "ok"
  }

  // Changes the apps in a copy of the file and writes it, keeping every field it doesn't know.
  function change(edit) {
    if (!root.writable) return
    var next = JSON.parse(JSON.stringify(root.doc))
    if (!root.isObject(next.apps)) next.apps = {}
    var before = JSON.stringify(next)
    edit(next.apps)
    if (JSON.stringify(next) === before && root.fileState === "ok") return
    root.doc = next
    root.fileState = "ok"
    file.setText(JSON.stringify(next, null, 2) + "\n")
  }

  function entryOf(apps, cls) {
    var entry = root.isObject(apps[cls]) ? apps[cls] : { style: "custom" }
    apps[cls] = entry
    return entry
  }

  function setStyle(cls, style) {
    if (root.styleIds.indexOf(style) === -1) return
    root.change(function(apps) {
      if (style === "default") {
        delete apps[cls]
        return
      }
      var entry = root.entryOf(apps, cls)
      entry.style = style
      if (style !== "custom") return
      if (typeof entry.lowercase !== "boolean") entry.lowercase = false
      if (typeof entry.period !== "boolean") entry.period = true
      if (typeof entry.cleanup !== "boolean") entry.cleanup = true
      if (typeof entry.notes !== "string") entry.notes = ""
    })
  }

  function setFlag(cls, key, value) {
    root.change(function(apps) { root.entryOf(apps, cls)[key] = value === true })
  }

  function setNotes(cls, text) {
    root.change(function(apps) { root.entryOf(apps, cls).notes = String(text || "").slice(0, 500) })
  }

  function dropdownOpened(dropdown, open) {
    if (open) {
      root.openDropdown = dropdown
      var top = dropdown.mapToItem(root, 0, dropdown.rowHeight).y + Style.spacing.xxs
      var n = root.styleIds.length
      var list = n * dropdown.popupRowHeight + (n - 1) * Style.spacing.labelGap
        + 2 * (Style.normalBorderWidth + Style.spacing.hairline)
      root.overflow = Math.max(0, Math.ceil(top + list + Style.spacing.xxs - root.height))
    } else if (root.openDropdown === dropdown) {
      root.openDropdown = null
      root.overflow = 0
    }
  }

  FileView {
    id: file
    path: root.path
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.read(text())
    onLoadFailed: function(error) {
      if (error === FileViewError.FileNotFound) {
        root.doc = ({})
        root.fileState = "missing"
      } else {
        root.fileState = "invalid"
      }
    }
    onFileChanged: reload()
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  // A setting that's on or off: its name, and a switch at the end. The whole row takes the click.
  component SwitchRow: Item {
    id: switchRow

    property string label: ""
    property bool checked: false

    signal toggled()

    height: root.rowHeight

    Label {
      anchors.left: parent.left
      anchors.right: knob.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: switchRow.label
    }

    ToggleSwitch {
      id: knob
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: switchRow.checked
      interactive: false
      trackHeight: Style.space(18)
      foreground: Commons.Color.popups.text
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: switchRow.toggled()
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(8)

    Item {
      width: parent.width
      height: Math.max(title.implicitHeight, statusText.implicitHeight)

      Label {
        id: title
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("title")
        font.pixelSize: Style.font.subtitle
        font.bold: true
        elide: Text.ElideNone
      }

      Label {
        id: statusText
        anchors.left: title.right
        anchors.right: parent.right
        anchors.leftMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: root.status
        color: root.statusAlert ? Commons.Color.urgent : root.dim
        font.pixelSize: Style.font.bodySmall
      }
    }

    PanelSeparator { foreground: Commons.Color.popups.text }

    PanelSectionHeader {
      text: strings.t("appStyles")
      foreground: Commons.Color.popups.text
    }

    Label {
      visible: root.fileState === "invalid" || (root.writable && root.appList.length === 0)
      width: parent.width
      text: root.fileState === "invalid" ? strings.t("unreadable") : strings.t("noApps")
      color: root.dim
    }

    Flickable {
      id: flick
      visible: root.writable && root.appList.length > 0
      width: parent.width
      height: Math.min(list.implicitHeight, root.maxListHeight)
      contentWidth: width
      contentHeight: list.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      flickableDirection: Flickable.VerticalFlick
      interactive: contentHeight > height

      QQC.ScrollBar.vertical: QQC.ScrollBar {
        id: scrollBar
        policy: QQC.ScrollBar.AsNeeded
      }

      WheelScroll {
        flickable: flick
        stepHeight: root.rowHeight
      }

      Column {
        id: list
        width: flick.width - (flick.interactive ? scrollBar.width + Style.space(4) : 0)

        Repeater {
          model: root.appList

          Column {
            id: app

            required property var modelData

            readonly property string cls: modelData.cls
            readonly property var entry: root.isObject(root.fileApps[cls]) ? root.fileApps[cls] : null
            readonly property string style: entry && root.styleIds.indexOf(entry.style) !== -1 ? entry.style : "default"
            readonly property bool lowercase: !!entry && typeof entry.lowercase === "boolean" ? entry.lowercase : false
            readonly property bool period: !!entry && typeof entry.period === "boolean" ? entry.period : true
            readonly property bool cleanup: !!entry && typeof entry.cleanup === "boolean" ? entry.cleanup : true
            readonly property string notes: !!entry && typeof entry.notes === "string" ? entry.notes.slice(0, 500) : ""

            width: list.width

            Item {
              width: parent.width
              height: root.rowHeight

              Label {
                anchors.left: parent.left
                anchors.right: dropdown.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: app.modelData.name
              }

              Dropdown {
                id: dropdown
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: root.dropdownWidth
                height: root.controlHeight
                showLabel: false
                rowHeight: root.controlHeight
                popupRowHeight: root.controlHeight
                options: root.styleOptions
                onChanged: function(value) { root.setStyle(app.cls, value) }
                onPopupOpenChanged: root.dropdownOpened(dropdown, popupOpen)

                // Choosing assigns the value outright, which would undo a plain binding.
                Binding {
                  target: dropdown
                  property: "value"
                  value: app.style
                }
              }
            }

            Column {
              visible: app.style === "custom"
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: root.indent

              SwitchRow {
                width: parent.width
                label: strings.t("lowercase")
                checked: app.lowercase
                onToggled: root.setFlag(app.cls, "lowercase", !app.lowercase)
              }

              SwitchRow {
                width: parent.width
                label: strings.t("period")
                checked: app.period
                onToggled: root.setFlag(app.cls, "period", !app.period)
              }

              SwitchRow {
                width: parent.width
                label: strings.t("cleanup")
                checked: app.cleanup
                onToggled: root.setFlag(app.cls, "cleanup", !app.cleanup)
              }

              Item {
                width: parent.width
                height: root.rowHeight + Style.space(4)

                Label {
                  id: notesLabel
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  text: strings.t("instructions")
                  elide: Text.ElideNone
                }

                TextField {
                  id: notesField
                  anchors.left: notesLabel.right
                  anchors.right: parent.right
                  anchors.leftMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  verticalPadding: Style.space(4)
                  foreground: Commons.Color.popups.text
                  maximumLength: 500
                  placeholderText: strings.t("instructionsPlaceholder")
                  onEditingFinished: root.setNotes(app.cls, text)
                  onActiveFocusChanged: root.editing = activeFocus

                  Keys.onPressed: function(event) {
                    if (event.key !== Qt.Key_Escape && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
                    root.setNotes(app.cls, notesField.text)
                    if (typeof root.doneEditing === "function") root.doneEditing()
                    event.accepted = true
                  }

                  // The file's notes, except while they're being typed.
                  Binding on text {
                    when: !notesField.activeFocus
                    value: app.notes
                    restoreMode: Binding.RestoreNone
                  }

                  // Closing the popup keeps what was typed.
                  Connections {
                    target: root
                    function onShownChanged() {
                      if (!root.shown && notesField.activeFocus) root.setNotes(app.cls, notesField.text)
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
