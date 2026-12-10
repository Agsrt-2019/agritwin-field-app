import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property var records: []
  property string message: ''
  signal recordSelected(var record)
  signal refreshRequested()
  Rectangle { anchors.fill: parent; color: graphite.night }
  Column {
    anchors.fill: parent; anchors.margins: 18; spacing: 12
    Row {
      width: parent.width
      Text { text: 'Sent back'; color: graphite.nightInk; font.pixelSize: 24; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
      Item { width: Math.max(0, parent.width - 160); height: 1 }
      ToolButton { text: 'Back'; onClicked: root.visible = false }
      ToolButton { text: 'Refresh'; onClicked: root.refreshRequested() }
    }
    Text { visible: root.message.length > 0; text: root.message; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
    Text { visible: root.records.length === 0 && root.message.length === 0; text: 'No sent-back work.'; color: graphite.nightMuted }
    ListView {
      width: parent.width; height: parent.height - 65; spacing: 8; clip: true; model: root.records
      delegate: Button {
        required property var modelData
        width: ListView.view.width; height: contentColumn.implicitHeight + 22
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
