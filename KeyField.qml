import QtQuick
import qs.Commons

// A one-line field that is edited from typed keys alone. Ripe's two text
// fields (a session length and a mix name) are deliberately not Qt's
// TextInput: pasting into a TextInput reads the clipboard synchronously on
// the shell's GUI thread, and on Wayland a clipboard owner that feeds bytes
// slowly can hold the whole shell up for as long as it likes. This field has
// no paste, no drag and drop, and no input-method hookup, so nothing it does
// ever touches the clipboard, on any Qt version.
//
// Focus it to edit. Everything starts selected, so the first character typed
// replaces the old text; Backspace deletes, Ctrl+Backspace or Ctrl+U clears,
// Enter emits accepted() and Esc emits escaped().
Item {
  id: root

  property string text: ""
  property int maximumLength: 32
  // Only 0-9 are accepted.
  property bool digitsOnly: false
  property color color: "white"
  property color selectionColor: "transparent"
  property string fontFamily: Style.font.family
  property int fontPixelSize: Style.font.body
  property bool fontBold: false
  property int horizontalAlignment: Text.AlignLeft

  // True while the whole text is selected and will be replaced by typing.
  property bool replacing: false

  signal accepted()
  signal escaped()

  function selectAll() {
    replacing = text !== ""
  }

  function insert(typed) {
    var accepted = ""
    for (var i = 0; i < typed.length; i++) {
      var ch = typed.charAt(i)
      // Control characters (tab, escape, delete, ...) are never text here.
      if (ch < " " || ch === "\u007f") continue
      if (digitsOnly && (ch < "0" || ch > "9")) continue
      accepted += ch
    }
    if (accepted === "") return
    var base = replacing ? "" : text
    replacing = false
    text = (base + accepted).slice(0, maximumLength)
  }

  activeFocusOnTab: false
  clip: true
  onActiveFocusChanged: if (!activeFocus) replacing = false

  Keys.onPressed: function(event) {
    var mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)
    var key = event.key
    // Paste in every spelling is swallowed here, before anything else can
    // act on it.
    if (event.matches(StandardKey.Paste) || (key === Qt.Key_Insert && (event.modifiers & Qt.ShiftModifier))) {
      event.accepted = true
      return
    }
    if (key === Qt.Key_Return || key === Qt.Key_Enter) {
      root.accepted()
    } else if (key === Qt.Key_Escape) {
      root.escaped()
    } else if (key === Qt.Key_Backspace) {
      if (root.replacing || (mods & Qt.ControlModifier)) root.text = ""
      else root.text = root.text.slice(0, -1)
      root.replacing = false
    } else if (key === Qt.Key_Delete) {
      if (root.replacing) root.text = ""
      root.replacing = false
    } else if ((mods & Qt.ControlModifier) && key === Qt.Key_U) {
      root.text = ""
      root.replacing = false
    } else if ((mods & Qt.ControlModifier) && key === Qt.Key_A) {
      root.selectAll()
    } else if (mods === 0 && event.text !== "") {
      root.insert(event.text)
    } else if (key === Qt.Key_Left || key === Qt.Key_Right || key === Qt.Key_Home || key === Qt.Key_End) {
      // There is no movable cursor; arrows just drop the selection.
      root.replacing = false
    } else if (key === Qt.Key_Tab || key === Qt.Key_Backtab || key === Qt.Key_Up || key === Qt.Key_Down) {
      // Let the panel have these.
      return
    }
    // Every other key stays in the field while it is being edited.
    event.accepted = true
  }

  Rectangle {
    // The selection, while typing would replace the text.
    visible: root.replacing && root.activeFocus
    x: label.x + label.contentX
    anchors.verticalCenter: parent.verticalCenter
    width: label.contentWidth
    height: label.contentHeight
    radius: Math.min(2, Style.cornerRadius)
    color: root.selectionColor
  }

  Text {
    id: label
    // Keep the end of a long name in view, as a text field would.
    readonly property bool overflowing: contentWidth > root.width - caret.width - 1
    readonly property real contentX: horizontalAlignment === Text.AlignHCenter ? (width - contentWidth) / 2 : 0
    x: overflowing ? root.width - caret.width - 1 - contentWidth : 0
    width: overflowing ? contentWidth : root.width
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: root.text
    color: root.color
    font.family: root.fontFamily
    font.pixelSize: root.fontPixelSize
    font.bold: root.fontBold
    horizontalAlignment: overflowing ? Text.AlignLeft : root.horizontalAlignment
  }

  Rectangle {
    id: caret
    visible: root.activeFocus && !root.replacing
    x: label.x + label.contentX + label.contentWidth + 1
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(1, Style.space(1.5))
    height: root.fontPixelSize * 1.15
    color: root.color
    opacity: blink.on ? 1 : 0

    Timer {
      id: blink
      property bool on: true
      interval: 530
      repeat: true
      running: caret.visible && Style.duration(100) > 0
      onRunningChanged: on = true
      onTriggered: on = !on
    }
  }

  // Any click focuses the field and selects its text. Middle and right
  // clicks are taken too, so a primary-selection paste never reaches
  // anything underneath.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    cursorShape: Qt.IBeamCursor
    onPressed: function(mouse) {
      if (mouse.button === Qt.LeftButton) {
        root.forceActiveFocus()
        root.selectAll()
      }
    }
  }
}
