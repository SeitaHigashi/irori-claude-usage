pragma ComponentBehavior: Bound
import QtQuick

// The Claude usage panel under the right island: per window the percent left, a bar and when it
// resets; plan, last update and a refresh button at the bottom. The gear shows the settings.
// It exists only while open. Opening it reads the usage if the last read is older than 60 s;
// the "in 2 h 10 min" text is redrawn once a minute while it is open.
Column {
  id: root
  required property var api
  readonly property var st: api.state
  readonly property var t: api.theme
  // Colour mode: irori's theme tokens where this irori has them (fixed light values on older ones).
  function ink(a) { return api?.theme?.ink ? api.theme.ink(a) : Qt.rgba(0, 0, 0, a); }
  readonly property color card: api?.theme?.card ?? "white"
  readonly property color warn: api?.theme?.danger ?? "#B03A2E"
  property double now: Date.now()
  width: 340
  spacing: 14

  Component.onCompleted: if (api.active) st?.refresh(60 * 1000)
  Component.onDestruction: if (st) st.settingsOpen = false
  Connections {
    target: root.api
    function onActiveChanged() { if (root.api.active) root.st?.refresh(60 * 1000); }
  }
  Timer {
    running: root.api.active
    interval: 60 * 1000
    repeat: true
    onTriggered: root.now = Date.now()
  }
  Connections {
    target: root.st
    function onUpdatedAtChanged() { root.now = Date.now(); }
  }

  readonly property var days: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  function hm(ms) { return Qt.formatDateTime(new Date(ms), "H:mm"); }
  function inText(ms) {
    const m = Math.max(0, Math.round((ms - now) / 60000));
    if (m < 60) return "in " + m + " min";
    const h = Math.floor(m / 60);
    if (h < 24) return "in " + h + " h " + (m % 60) + " min";
    return "in " + Math.floor(h / 24) + " d " + (h % 24) + " h";
  }
  function resetText(w, weekly) {
    if (!w?.resetsAt) return "";
    if (now >= w.resetsAt) return "Reset";
    if (!weekly) return "Resets at " + hm(w.resetsAt) + " · " + inText(w.resetsAt);
    const d = new Date(w.resetsAt);
    return "Resets " + days[d.getDay()] + " " + (d.getMonth() + 1) + "/" + d.getDate() + ", " + hm(w.resetsAt);
  }

  component Icon: Text {
    property int code
    text: String.fromCodePoint(code)
    font.family: root.t.mono
    font.pixelSize: root.t.iconMd
    color: root.t.fg
  }
  component IconButton: Rectangle {
    id: ib
    property int code
    property bool enabled_: true
    signal clicked()
    width: 28; height: 28; radius: 8
    color: hover.containsMouse ? root.ink(0.09) : root.ink(0.05)
    opacity: enabled_ ? 1 : 0.4
    Icon { anchors.centerIn: parent; code: ib.code }
    MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
      onClicked: if (ib.enabled_) ib.clicked() }
  }
  component Small: Text {
    width: parent.width
    wrapMode: Text.Wrap
    font.family: root.t.font
    font.pixelSize: root.t.textSm
    color: root.t.fgDim
  }

  // ---- Header ----
  Item {
    width: parent.width
    height: 28
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.st?.settingsOpen ? "Claude usage · Settings" : "Claude usage"
      font.family: root.t.font; font.pixelSize: root.t.textLg; font.weight: Font.DemiBold; color: root.t.fg
    }
    IconButton {
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
      code: root.st?.settingsOpen ? 0xF0156 : 0xF0493   // close / cog
      onClicked: root.st.settingsOpen = !root.st.settingsOpen
    }
  }

  // ---- Settings ----
  Column {
    visible: root.st?.settingsOpen ?? false
    width: parent.width
    spacing: 8
    Text { text: "Show on the island"; font.family: root.t.font; font.pixelSize: root.t.textMd; font.weight: Font.Medium; color: root.t.fg }
    Rectangle {
      width: seg.implicitWidth + 6; height: 32; radius: 9
      color: root.ink(0.05)
      Row {
        id: seg
        anchors.centerIn: parent
        spacing: 3
        Repeater {
          model: ["5 hours", "Weekly", "Both"]
          Rectangle {
            id: opt
            required property string modelData
            readonly property bool on: (root.st?.show ?? "5 hours") === modelData
            width: optText.implicitWidth + 20; height: 26; radius: 7
            color: on ? root.card : "transparent"
            Text { id: optText; anchors.centerIn: parent; text: opt.modelData; font.family: root.t.font; font.pixelSize: root.t.textMd
              font.weight: opt.on ? Font.DemiBold : Font.Normal; color: root.t.fg }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.api.set("show", opt.modelData) }
          }
        }
      }
    }
    Small { text: "Both shows the 5-hour and weekly numbers side by side, 5-hour first." }
    Item { width: 1; height: 4 }
    Text { text: "Warn at"; font.family: root.t.font; font.pixelSize: root.t.textMd; font.weight: Font.Medium; color: root.t.fg }
    Row {
      spacing: 8
      Rectangle {
        width: 80; height: 30; radius: 8
        color: root.card
        border.color: warnIn.activeFocus ? root.t.accent : root.t.outline
        TextInput {
          id: warnIn
          anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
          verticalAlignment: TextInput.AlignVCenter
          horizontalAlignment: TextInput.AlignRight
          font.family: root.t.mono; font.pixelSize: root.t.textMd; color: root.t.fg
          selectByMouse: true
          validator: IntValidator { bottom: 0; top: 100 }
          text: String(root.st?.warnAt ?? 20)
          onEditingFinished: {
            const v = parseInt(text);
            if (!isNaN(v) && v !== root.st.warnAt) root.api.set("warnAt", v);
            text = Qt.binding(() => String(root.st?.warnAt ?? 20));
          }
        }
      }
      Text { anchors.verticalCenter: parent.verticalCenter; text: "% left or less turns red"
        font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.fgDim }
    }
  }

  // ---- Windows ----
  Column {
    visible: !(root.st?.settingsOpen ?? false) && (root.st?.hasData ?? false)
    width: parent.width
    spacing: 14
    opacity: root.st?.error ? 0.45 : 1
    Repeater {
      model: [
        { label: "5-hour window", key: "five", weekly: false },
        { label: "Weekly", key: "week", weekly: true }
      ]
      Column {
        id: win
        required property var modelData
        readonly property var w: root.st?.[modelData.key] ?? null
        readonly property int pct: root.st ? root.st.left(w, root.now) : -1
        readonly property bool low: root.st?.low(pct) ?? false
        visible: w !== null
        width: parent.width
        spacing: 6
        Item {
          width: parent.width
          height: pctText.implicitHeight
          Text {
            anchors.baseline: pctText.baseline
            text: win.modelData.label
            font.family: root.t.font; font.pixelSize: root.t.textMd; font.weight: Font.Medium; color: root.t.fg
          }
          Text {
            anchors.right: pctText.left; anchors.rightMargin: 8; anchors.baseline: pctText.baseline
            text: "left"
            font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.fgDim
          }
          Text {
            id: pctText
            anchors.right: parent.right
            text: win.pct + "%"
            font.family: root.t.mono; font.pixelSize: root.t.textXl; font.weight: Font.Medium
            color: win.low ? root.warn : root.t.fg
          }
        }
        Rectangle {
          width: parent.width; height: 6; radius: 3
          color: root.ink(0.08)
          Rectangle {
            width: parent.width * Math.max(0, win.pct) / 100; height: parent.height; radius: 3
            color: win.low ? root.warn : root.t.accent
          }
        }
        Small { text: root.resetText(win.w, win.modelData.weekly); visible: text !== "" }
      }
    }
  }

  // ---- Messages ----
  Text {
    readonly property string err: root.st?.error ?? ""
    visible: !(root.st?.settingsOpen ?? false) && text !== ""
    width: parent.width
    wrapMode: Text.Wrap
    font.family: root.t.font; font.pixelSize: root.t.textMd; lineHeight: 1.2
    color: err === "failed" || err === "expired" ? root.warn : root.t.fg
    text: err === "login" ? "Log in with Claude Code first (no " + (root.st?.credFile ?? "").replace(/^\/home\/[^\/]+/, "~") + ")."
      : err === "expired" ? "Couldn't renew the login: start Claude Code once."
      : err === "failed" ? (root.st?.hasData ? "Couldn't update. Values from " + root.hm(root.st.updatedAt) + "." : "Couldn't read the usage.")
      : (!(root.st?.hasData ?? false) ? (root.st?.busy ? "Loading…" : "") : "")
  }

  // ---- Footer ----
  Rectangle { width: parent.width; height: 1; color: root.ink(0.06); visible: !(root.st?.settingsOpen ?? false) }
  Item {
    visible: !(root.st?.settingsOpen ?? false)
    width: parent.width
    height: 28
    Text {
      anchors.verticalCenter: parent.verticalCenter
      readonly property string plan: root.st?.plan ? root.st.plan.charAt(0).toUpperCase() + root.st.plan.slice(1) : ""
      text: [plan, root.st?.updatedAt ? "updated " + root.hm(root.st.updatedAt) : ""].filter(s => s).join(" · ")
      font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.fgDim
    }
    IconButton {
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
      code: 0xF0450   // refresh
      enabled_: !(root.st?.busy ?? false)
      onClicked: root.st.refresh()
    }
  }
}
