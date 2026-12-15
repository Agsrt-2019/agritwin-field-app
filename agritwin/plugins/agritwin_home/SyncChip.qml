import QtQuick
import QtQuick.Controls

Button {
  id: root
  objectName: 'syncChip'
  property var metrics: Metrics {}
  property var graphite
  property int waiting: 0
  property bool sending: false
  property int pillHeight: 36
  text: sending ? "Sending %1…".arg(waiting) : waiting > 0 ? "%1 waiting".arg(waiting) : "All sent"
  implicitWidth: 14 + 7 + 7 + label.implicitWidth + 14
  implicitHeight: 48
  height: 48
  padding: 0
  topInset: 0
  bottomInset: 0
  background: Item {
    Rectangle { objectName: 'syncPill'; anchors.centerIn: parent; width: parent.width; height: root.pillHeight; radius: height / 2; color: root.waiting > 0 ? "#352d20" : "#203629"; border.color: root.waiting > 0 ? "#665132" : "#315c40" }
  }
  contentItem: Item {
    Row { objectName: 'syncContent'; anchors.centerIn: parent; spacing: 7
      Rectangle { objectName: 'syncDot'; width: 7; height: 7; radius: 4; color: root.sending || root.waiting > 0 ? graphite.amber : graphite.leaf; anchors.verticalCenter: parent.verticalCenter }
      Text { id: label; objectName: 'syncLabel'; text: root.text; color: graphite.nightInk; font.pixelSize: 12; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
    }
  }
}
