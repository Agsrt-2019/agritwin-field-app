import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  signal signOutRequested()
  Rectangle { anchors.fill: parent; color: graphite.night }
  Column {
    anchors.centerIn: parent; width: Math.min(parent.width - 48, 440); spacing: 20
    Text { text: 'AgriTwin'; color: graphite.leaf; font.pixelSize: 32; font.bold: true }
    Text { width: parent.width; text: 'AgriTwin for owners and supervisors is coming to the app. For now, use agritwin.manchitraprajna.com.'; color: graphite.nightInk; font.pixelSize: 18; wrapMode: Text.Wrap }
    Button { text: 'Open in browser'; onClicked: Qt.openUrlExternally('https://agritwin.manchitraprajna.com') }
    Button { text: 'Sign out'; onClicked: root.signOutRequested() }
  }
}
