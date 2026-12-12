import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property var records: []
  property string message: ''
  property double safeTop: 0
  property double safeBottom: 0
  signal recordSelected(var record)
  signal refreshRequested()
  Rectangle { anchors.fill: parent; color: graphite.night
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mouse.accepted = true }
  }
  Column {
    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18; anchors.topMargin: root.safeTop + 18; anchors.bottomMargin: root.safeBottom + 18; spacing: 12
    Row {
      width: parent.width; spacing: 3
      Text { id: sentBackTitle; text: 'Sent back'; color: graphite.nightInk; font.pixelSize: 24; font.bold: true; anchors.verticalCenter: parent.verticalCenter; width: Math.min(140, parent.width - 130); elide: Text.ElideRight }
      Item { width: Math.max(0, parent.width - sentBackTitle.width - 127); height: 1 }
      ToolButton { text: 'Back'; width: 48; height: 48; contentItem: Text { text: parent.text; color: root.graphite.nightInk; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter } background: Rectangle { radius: 18; color: root.graphite.night3 } onClicked: root.visible = false }
      ToolButton { text: 'Refresh'; width: 70; height: 48; contentItem: Row { anchors.centerIn: parent; spacing: 3; Image { width: 16; height: 16; source: 'icons/ic_refresh_white_24dp.svg'; sourceSize.width: 16 * Screen.devicePixelRatio; sourceSize.height: 16 * Screen.devicePixelRatio; anchors.verticalCenter: parent.verticalCenter } Text { text: 'Refresh'; color: root.graphite.nightInk; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter } } background: Rectangle { radius: 18; color: root.graphite.night3 } onClicked: root.refreshRequested() }
    }
    Text { visible: root.message.length > 0; text: root.message; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
    Rectangle { visible: root.records.length === 0 && root.message.length === 0; width: parent.width; height: 128; radius: 20; color: root.graphite.night2; border.color: root.graphite.nightLine
      Column { anchors.centerIn: parent; spacing: 8
        Text { text: 'Nothing to review'; color: root.graphite.nightInk; font.pixelSize: 18; font.bold: true; anchors.horizontalCenter: parent.horizontalCenter }
        Text { text: 'Returned records will appear here.'; color: root.graphite.nightMuted; font.pixelSize: 13; anchors.horizontalCenter: parent.horizontalCenter }
      }
    }
    ListView {
      width: parent.width; height: Math.max(120, parent.height - 145 - root.safeBottom); spacing: 8; clip: true; model: root.records
      delegate: Button {
        required property var modelData
        width: ListView.view.width; height: contentColumn.implicitHeight + 24; padding: 14
        background: Rectangle { radius: 20; color: root.graphite.night2; border.color: root.graphite.nightLine }
        contentItem: Column { id: contentColumn; spacing: 4
          Text { text: modelData.form + (modelData.plant_id ? ' · ' + modelData.plant_id : ''); color: root.graphite.nightInk; font.bold: true }
          Text { text: modelData.reason || 'No review reason supplied'; color: root.graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
          Text { text: modelData.recorded_at || ''; color: root.graphite.nightMuted; font.pixelSize: 11 }
        }
        onClicked: root.recordSelected(modelData)
      }
    }
  }
}
