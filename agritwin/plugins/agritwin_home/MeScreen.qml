import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property string name: ''
  property string username: ''
  property string farm: ''
  property double safeTop: 0
  property double safeBottom: 0
  signal toolRequested(string tool)
  signal syncRequested()
  signal aboutRequested()
  signal signOutRequested()
  signal navigationRequested(string destination)
  Rectangle { anchors.fill: parent; color: graphite.ivory
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mouse.accepted = true }
  }
  Flickable { objectName: 'meFlickable'; anchors.fill: parent; contentHeight: content.implicitHeight + 110 + root.safeTop + root.safeBottom; clip: true
    Column { id: content; width: Math.max(0, parent.width - root.metrics.screenMargin * 2); anchors.horizontalCenter: parent.horizontalCenter; topPadding: root.safeTop + 20; spacing: root.metrics.cardGap
      Row { width: parent.width; spacing: 13
        Rectangle { width: 58; height: 58; radius: 29; color: graphite.leafSoft; Text { anchors.centerIn: parent; text: root.name.length ? root.name.charAt(0).toUpperCase() : '?'; color: graphite.leafDeep; font.pixelSize: 23; font.bold: true } }
        Column { anchors.verticalCenter: parent.verticalCenter; spacing: 3
          Text { text: root.name || 'Field worker'; color: graphite.ink; font.pixelSize: 21; font.bold: true; wrapMode: Text.Wrap; maximumLineCount: 2; width: Math.max(0, content.width - 76) }
          Text { text: root.username; visible: root.username.length > 0; color: graphite.muted; font.pixelSize: 13; elide: Text.ElideRight; width: Math.max(0, content.width - 76) }
          Text { text: root.farm; visible: root.farm.length > 0; color: graphite.muted; font.pixelSize: 13; elide: Text.ElideRight; width: Math.max(0, content.width - 76) }
        }
      }
      ToolGroup { width: parent.width; graphite: root.graphite; groupTitle: 'TOOLS'; items: ['GPS & position details', 'Layers & legend', 'Measure', 'Navigate to a point', 'Bookmarks', 'Tracking', 'Snapping & drawing aids', 'Search', 'Settings', 'Message log']; onSelected: item => root.toolRequested(item) }
      ToolGroup { width: parent.width; graphite: root.graphite; groupTitle: 'APP'; items: ['Sync settings', 'About AgriTwin', 'Sign out']; onSelected: item => { if (item === 'Sync settings') root.syncRequested(); else if (item === 'About AgriTwin') root.aboutRequested(); else root.signOutRequested() } }
    }
  }
  BottomNav { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: root.safeBottom + root.metrics.cardGap; width: parent.width; graphite: root.graphite; current: 'me'; light: true; onNavigate: destination => root.navigationRequested(destination) }
}
