import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property var divisions: []
  property string lastUpdated: ''
  property var progressByProject: ({})
  signal refreshRequested()
  signal divisionSelected(var division)
  signal signOutRequested()
  Rectangle { anchors.fill: parent; color: graphite.night }
  Column {
    anchors.fill: parent; anchors.margins: 20; spacing: 14
    Row {
      width: parent.width
      Text { text: 'Today'; color: graphite.nightInk; font.pixelSize: 28; font.bold: true; font.family: graphite.fontFamily; anchors.verticalCenter: parent.verticalCenter }
      Item { width: Math.max(0, parent.width - 170); height: 1 }
      ToolButton { text: '↻'; onClicked: root.refreshRequested() }
      ToolButton { text: 'Sign out'; onClicked: root.signOutRequested() }
    }
    Text { visible: root.lastUpdated.length > 0; text: 'Last updated ' + root.lastUpdated; color: graphite.nightMuted; font.pixelSize: 13 }
    ListView {
      id: list; width: parent.width; height: parent.height - 60; clip: true; spacing: 10; model: root.divisions
      delegate: Rectangle {
        required property var modelData
        width: list.width; height: cardColumn.implicitHeight + 28; radius: graphite.radius; color: graphite.night2
        Column {
          id: cardColumn; anchors.fill: parent; anchors.margins: 14; spacing: 7
          Row {
            width: parent.width; spacing: 8
            Text { text: modelData.title; color: graphite.nightInk; font.pixelSize: 17; font.bold: true; elide: Text.ElideRight; width: parent.width - badge.width - 8 }
            Rectangle { id: badge; radius: 9; color: modelData.badge === 'Sent back' ? graphite.coral : modelData.badge === 'In progress' ? graphite.leafDeep : graphite.amber; width: badgeText.implicitWidth + 16; height: 25
              Text { id: badgeText; anchors.centerIn: parent; text: modelData.badge; color: 'white'; font.pixelSize: 11 }
            }
          }
          Text { visible: modelData.subtitle.length > 0; text: modelData.subtitle; color: graphite.nightMuted; font.pixelSize: 13 }
          Text { visible: modelData.due_label.length > 0; text: modelData.due_label; color: modelData.due_label.indexOf('Overdue') === 0 ? graphite.coral : graphite.nightMuted; font.pixelSize: 12 }
          ProgressBar { visible: root.progressByProject[modelData.project] !== undefined; width: parent.width; value: root.progressByProject[modelData.project] || 0 }
        }
        MouseArea { anchors.fill: parent; onClicked: root.divisionSelected(modelData) }
      }
      property bool refreshArmed: true
      onVerticalOvershootChanged: {
        if (verticalOvershoot < -80 && refreshArmed) { refreshArmed = false; root.refreshRequested(); }
        if (verticalOvershoot >= 0) refreshArmed = true;
      }
    }
  }
}
