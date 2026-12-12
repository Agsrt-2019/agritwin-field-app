import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var metrics: Metrics {}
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
  Flickable {
    anchors.fill: parent; contentWidth: width; contentHeight: sentBackContent.implicitHeight + root.safeBottom + 24; clip: true; boundsBehavior: Flickable.StopAtBounds
    Column {
    id: sentBackContent
    width: parent.width - root.metrics.screenMargin * 2
    anchors.horizontalCenter: parent.horizontalCenter; topPadding: root.safeTop + 18; bottomPadding: root.safeBottom + 18; spacing: root.metrics.cardGap
    Row {
      width: parent.width; spacing: 3
      Text { id: sentBackTitle; text: 'Sent back'; color: graphite.nightInk; font.pixelSize: 24; font.bold: true; anchors.verticalCenter: parent.verticalCenter; width: Math.min(140, parent.width - 130); elide: Text.ElideRight }
      Item { width: Math.max(0, parent.width - sentBackTitle.width - 127); height: 1 }
      ToolButton { text: 'Back'; width: 48; height: 48; contentItem: Text { text: parent.text; color: root.graphite.nightInk; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter } background: Rectangle { radius: 18; color: root.graphite.night3 } onClicked: root.visible = false }
      ToolButton { text: 'Refresh'; width: 70; height: 48; contentItem: Item { Row { anchors.centerIn: parent; spacing: 3; Image { width: 16; height: 16; source: 'icons/ic_refresh_white_24dp.svg'; sourceSize.width: 16 * Screen.devicePixelRatio; sourceSize.height: 16 * Screen.devicePixelRatio; anchors.verticalCenter: parent.verticalCenter } Text { text: 'Refresh'; color: root.graphite.nightInk; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter } } } background: Rectangle { radius: 18; color: root.graphite.night3 } onClicked: root.refreshRequested() }
    }
    Text { visible: root.message.length > 0; text: root.message; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
    Rectangle { visible: root.records.length === 0 && root.message.length === 0; width: parent.width; implicitHeight: emptyContent.implicitHeight + root.metrics.cardPadding * 2; radius: root.metrics.radiusCard; color: root.graphite.night2; border.color: root.graphite.nightLine
      Column { id: emptyContent; anchors.centerIn: parent; width: parent.width - root.metrics.cardPadding * 2; spacing: root.metrics.cardGap
        Text { text: 'Nothing to review'; color: root.graphite.nightInk; font.pixelSize: 18; font.bold: true; width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter }
        Text { text: 'Returned records will appear here.'; color: root.graphite.nightMuted; font.pixelSize: 13; width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter }
      }
    }
    Repeater {
      model: root.records
      delegate: Button {
        required property var modelData
        width: sentBackContent.width; implicitHeight: contentColumn.implicitHeight + 28; padding: 14
        background: Rectangle { radius: 20; color: root.graphite.night2; border.color: root.graphite.nightLine }
        contentItem: Column { id: contentColumn; spacing: 4
          Text { text: modelData.form + (modelData.plant_id ? ' · ' + modelData.plant_id : ''); color: root.graphite.nightInk; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
          Text { text: modelData.reason || 'No review reason supplied'; color: root.graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
          Text { text: modelData.recorded_at || ''; color: root.graphite.nightMuted; font.pixelSize: 11; width: parent.width }
        }
        onClicked: root.recordSelected(modelData)
      }
    }
    }
  }
}
