import QtQuick
import QtQuick.Controls

Column {
  id: root
  property var graphite
  property string groupTitle: ''
  property var items: []
  signal selected(string item)
  width: parent ? parent.width : 320
  spacing: 0
  Text { text: root.groupTitle; color: root.graphite.muted; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.5; bottomPadding: 8 }
  Rectangle { width: parent.width; height: rows.implicitHeight; radius: 21; color: root.graphite.paper; border.color: root.graphite.line
    Column { id: rows; anchors.fill: parent; anchors.leftMargin: 13; anchors.rightMargin: 13
      Repeater { model: root.items
        delegate: Button { required property string modelData; width: rows.width - 26; height: 51; flat: true
          contentItem: Row { spacing: 12
            Text { text: root.iconFor(modelData); color: modelData === 'Sign out' ? root.graphite.coral : root.graphite.leafDeep; font.pixelSize: 17; width: 22; anchors.verticalCenter: parent.verticalCenter }
            Text { text: modelData; color: modelData === 'Sign out' ? root.graphite.coral : root.graphite.ink; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 58 }
            Text { text: '›'; color: root.graphite.muted; font.pixelSize: 19; anchors.verticalCenter: parent.verticalCenter }
          }
          onClicked: root.selected(modelData)
        }
      }
    }
  }
  function iconFor(label) { var icons = {"GPS & position details":"⌖", "Layers & legend":"▤", "Measure":"↔", "Navigate to a point":"➤", "Bookmarks":"⚑", "Tracking":"⌁", "Snapping & drawing aids":"⌗", "Search":"⌕", "Settings":"⚙", "Message log":"≡", "Sync settings":"↻", "About AgriTwin":"ⓘ", "Sign out":"↪"}; return icons[label] || '•' }
}
