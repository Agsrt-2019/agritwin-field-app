import QtQuick
import QtQuick.Controls

Column {
  id: root
  property var metrics: Metrics {}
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
            Image { source: 'icons/' + root.iconFor(modelData).replace('.svg', '_dark.svg'); sourceSize.width: 20 * Screen.devicePixelRatio; sourceSize.height: 20 * Screen.devicePixelRatio; width: 22; height: 22; opacity: modelData === 'Sign out' ? 0.85 : 1; anchors.verticalCenter: parent.verticalCenter }
            Text { text: modelData; color: modelData === 'Sign out' ? root.graphite.coral : root.graphite.ink; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 58 }
            Image { source: 'icons/ic_chevron_right_white_24dp_dark.svg'; sourceSize.width: 18 * Screen.devicePixelRatio; sourceSize.height: 18 * Screen.devicePixelRatio; width: 18; height: 18; opacity: 0.78; anchors.verticalCenter: parent.verticalCenter }
          }
          onClicked: root.selected(modelData)
        }
      }
    }
  }
  function iconFor(label) { var icons = {"GPS & position details":"ic_location_white_24dp.svg", "Layers & legend":"ic_baseline-list_white_24dp.svg", "Measure":"ic_measurement_black_24dp.svg", "Navigate to a point":"ic_compass_arrow_24dp.svg", "Bookmarks":"ic_bookmark_black_24dp.svg", "Tracking":"ic_location_tracking_white_24dp.svg", "Snapping & drawing aids":"ic_snapping_white_24dp.svg", "Search":"ic_baseline_search_white.svg", "Settings":"ic_settings_white_24dp.svg", "Message log":"ic_message_log_black_24dp.svg", "Sync settings":"ic_cloud_synchronize_24dp.svg", "About AgriTwin":"ic_info_white_24dp.svg", "Sign out":"ic_logout_24dp.svg"}; return icons[label] || 'ic_list_black_24dp.svg' }
}
