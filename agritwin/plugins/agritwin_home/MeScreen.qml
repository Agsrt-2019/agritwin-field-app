import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property string name: ''
  property string username: ''
  property string farm: ''
  signal toolRequested(string tool)
  signal syncRequested()
  signal aboutRequested()
  signal signOutRequested()
  signal navigationRequested(string destination)
  Rectangle { anchors.fill: parent; color: graphite.ivory }
  Flickable { anchors.fill: parent; contentHeight: content.implicitHeight + 110; clip: true
    Column { id: content; width: parent.width - 36; anchors.horizontalCenter: parent.horizontalCenter; topPadding: 24; spacing: 18
      Row { width: parent.width; spacing: 13
        Rectangle { width: 58; height: 58; radius: 29; color: graphite.leafSoft; Text { anchors.centerIn: parent; text: root.name.length ? root.name.charAt(0).toUpperCase() : '?'; color: graphite.leafDeep; font.pixelSize: 23; font.bold: true } }
        Column { anchors.verticalCenter: parent.verticalCenter; spacing: 3
          Text { text: root.name || 'Field worker'; color: graphite.ink; font.pixelSize: 22; font.bold: true }
          Text { text: root.username + (root.farm ? ' · ' + root.farm : ''); color: graphite.muted; font.pixelSize: 12; elide: Text.ElideRight; width: content.width - 76 }
        }
      }
      ToolGroup { width: parent.width; graphite: root.graphite; groupTitle: 'TOOLS'; items: ['GPS & position details', 'Layers & legend', 'Measure', 'Navigate to a point', 'Bookmarks', 'Tracking', 'Snapping & drawing aids', 'Search', 'Settings', 'Message log']; onSelected: item => root.toolRequested(item) }
      ToolGroup { width: parent.width; graphite: root.graphite; groupTitle: 'APP'; items: ['Sync settings', 'About AgriTwin', 'Sign out']; onSelected: item => { if (item === 'Sync settings') root.syncRequested(); else if (item === 'About AgriTwin') root.aboutRequested(); else root.signOutRequested() } }
    }
  }
  BottomNav { anchors.bottom: parent.bottom; width: parent.width; graphite: root.graphite; current: 'me'; light: true; onNavigate: destination => root.navigationRequested(destination) }
}
