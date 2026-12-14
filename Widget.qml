pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

// Right island: a 16px ring and the percent left of the 5-hour window (or the weekly one, or both,
// as set in the panel's gear). Red at or below the warning level. A click opens the panel.
// Coming on screen reads the usage again if the last read is older than 5 minutes.
Item {
  id: root
  required property var api
  readonly property var st: api.state
  // Colour mode: irori's theme tokens where this irori has them (fixed light values on older ones).
  function ink(a) { return api?.theme?.ink ? api.theme.ink(a) : Qt.rgba(0, 0, 0, a); }
  readonly property color card: api?.theme?.card ?? "white"
  readonly property color warn: api?.theme?.danger ?? "#B03A2E"

  readonly property int five: st ? st.left(st.five, Date.now()) : -1
  readonly property int week: st ? st.left(st.week, Date.now()) : -1
  readonly property string mode: st?.show ?? "5 hours"
  readonly property int ringPct: mode === "Weekly" ? week : five
  readonly property bool none: !st || !st.hasData
  readonly property bool low: !none && (mode === "Both" ? (st.low(five) || st.low(week)) : st.low(ringPct))
  readonly property string label: none ? ""
    : mode === "Both" ? (five < 0 ? "–" : five) + " · " + (week < 0 ? "–" : week) + "%"
    : ringPct < 0 ? "–" : ringPct + "%"

  implicitWidth: api.vertical ? 32 : row.implicitWidth + 16
  implicitHeight: api.vertical ? (label ? 40 : 28) : 28

  onVisibleChanged: check()
  Connections {
    target: root.api
    function onActiveChanged() { root.check(); }
  }
  Component.onCompleted: check()
  function check() { if (api?.active && st) st.refresh(5 * 60 * 1000); }

  Rectangle {
    anchors.fill: parent
    radius: 9
    color: root.api.panelOpen ? root.ink(0.07) : "transparent"
  }

  component Ring: Shape {
    width: 16; height: 16
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.ink(0.12); strokeWidth: 2.5; fillColor: "transparent"
      PathAngleArc { centerX: 8; centerY: 8; radiusX: 6; radiusY: 6; startAngle: 0; sweepAngle: 360 }
    }
    ShapePath {
      strokeColor: root.low ? root.warn : root.api.theme.accent
      strokeWidth: 2.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap
      PathAngleArc { centerX: 8; centerY: 8; radiusX: 6; radiusY: 6; startAngle: -90
        sweepAngle: 360 * Math.max(0, root.none ? 0 : root.ringPct) / 100 }
    }
  }

  Row {
    id: row
    visible: !root.api.vertical
    anchors.centerIn: parent
    spacing: 6
    Ring { anchors.verticalCenter: parent.verticalCenter }
    Text {
      visible: root.label !== ""
      anchors.verticalCenter: parent.verticalCenter
      text: root.label
      font.family: root.api.theme.font
      font.pixelSize: root.api.theme.textMd
      font.weight: Font.Medium
      color: root.low ? root.warn : root.api.theme.fg
    }
  }
  Column {
    visible: root.api.vertical
    anchors.centerIn: parent
    spacing: 2
    Ring { anchors.horizontalCenter: parent.horizontalCenter }
    Text {
      visible: root.label !== ""
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.mode === "Both" ? root.five : root.label.replace("%", "")
      font.family: root.api.theme.font
      font.pixelSize: root.api.theme.textXs
      font.weight: Font.Medium
      color: root.low ? root.warn : root.api.theme.fg
    }
  }
}
