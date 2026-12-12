import QtQuick
import QtQuick.Controls

Button {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property int waiting: 0
  property bool sending: false
  text: sending ? "Sending %1…".arg(waiting) : waiting > 0 ? "%1 waiting".arg(waiting) : "All sent"
  implicitWidth: 12 + 7 + 7 + label.implicitWidth + 12
  implicitHeight: 48
  height: 48
  padding: 0
  background: Rectangle { width: root.width; height: root.height; anchors.centerIn: parent; radius: root.height / 2; color: root.waiting > 0 ? "#352d20" : "#203629"; border.color: root.waiting > 0 ? "#665132" : "#315c40" }
  contentItem: Row { spacing: 7; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
    Rectangle { width: 7; height: 7; radius: 4; color: root.sending ? graphite.amber : root.waiting > 0 ? graphite.amber : graphite.leaf; anchors.verticalCenter: parent.verticalCenter }
    Text { id: label; text: root.text; color: graphite.nightInk; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
  }
}
