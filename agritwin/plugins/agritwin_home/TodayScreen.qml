import QtQuick
import QtQuick.Controls
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var graphite
  property var divisions: []
  property string lastUpdated: ''
  property string workerName: ''
  property int queueCount: 0
  property int plantsToday: 0
  property int assignedCount: divisions.length
  property var progressByProject: ({})
  property var active: null
  property string greeting: FieldLogic.greeting(new Date().getHours())
  signal refreshRequested()
  signal divisionSelected(var division)
  signal signOutRequested()
  signal syncRequested()
  signal navigationRequested(string destination)
  Rectangle { anchors.fill: parent; color: graphite.ivory }
  Flickable { anchors.fill: parent; contentHeight: content.implicitHeight + 110; clip: true
    Column { id: content; width: parent.width - 36; anchors.horizontalCenter: parent.horizontalCenter; topPadding: 26; spacing: 19
      Row { width: parent.width; spacing: 10
        Rectangle { width: 48; height: 48; radius: 24; color: graphite.leafSoft; Text { anchors.centerIn: parent; text: root.workerName.length ? root.workerName.charAt(0).toUpperCase() : '?'; color: graphite.leafDeep; font.pixelSize: 19; font.bold: true } }
        Column { width: parent.width - 112; anchors.verticalCenter: parent.verticalCenter; spacing: 2
          Text { text: root.greeting; color: graphite.muted; font.pixelSize: 13 }
          Text { text: root.workerName || 'Your field day'; color: graphite.ink; font.pixelSize: 21; font.bold: true; elide: Text.ElideRight; width: parent.width }
        }
        SyncChip { graphite: root.graphite; waiting: root.queueCount; onClicked: root.syncRequested() }
      }
      Text { visible: root.lastUpdated.length > 0; text: 'UPDATED ' + root.lastUpdated.toUpperCase(); color: graphite.muted; font.pixelSize: 10; font.letterSpacing: 1.2 }
      Rectangle { width: parent.width; height: 222; radius: 28; color: graphite.night
        Column { anchors.fill: parent; anchors.margins: 21; spacing: 11
          Text { text: root.active ? 'NOW  ·  ' + String(root.active.subtitle || '').toUpperCase() : 'YOUR NEXT FIELD TASK'; color: graphite.leaf; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.4 }
          Text { text: root.active ? root.active.title : (root.divisions.length ? root.divisions[0].title : 'No divisions assigned'); color: graphite.nightInk; font.pixelSize: 27; font.bold: true; elide: Text.ElideRight; width: parent.width }
          Row { width: parent.width; spacing: 10
            Canvas { id: progressRing; width: 54; height: 54
              onPaint: { var c=getContext('2d'); c.clearRect(0,0,width,height); c.lineWidth=4; c.strokeStyle='#526057'; c.beginPath(); c.arc(width/2,height/2,22,0,Math.PI*2); c.stroke(); if (root.progressTotal > 0) { c.strokeStyle='#78d894'; c.lineCap='round'; c.beginPath(); c.arc(width/2,height/2,22,-Math.PI/2,-Math.PI/2+Math.PI*2*Math.min(1,root.progressDone/root.progressTotal)); c.stroke(); } }
              Text { anchors.centerIn: parent; text: root.progressAvailable ? root.progressDone + '/' + root.progressTotal : '—'; color: graphite.leaf; font.pixelSize: 11; font.bold: true }
              Connections { target: root; function onProgressDoneChanged() { progressRing.requestPaint() } function onProgressTotalChanged() { progressRing.requestPaint() } }
            }
            Column { anchors.verticalCenter: parent.verticalCenter; spacing: 3
              Text { text: 'DIVISION PROGRESS'; color: graphite.nightMuted; font.pixelSize: 10; font.letterSpacing: 1 }
              Text { text: root.progressAvailable ? root.progressDone + ' of ' + root.progressTotal + ' plants' : 'Progress not available'; color: graphite.nightInk; font.pixelSize: 14 }
            }
          }
          Row { width: parent.width; spacing: 9
            Button { width: parent.width - 58; height: 48; text: 'Continue recording'; enabled: root.divisions.length > 0
              background: Rectangle { radius: 24; color: graphite.paper }
              contentItem: Text { text: parent.text; color: graphite.ink; font.pixelSize: 14; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
              onClicked: if (root.divisions.length) root.divisionSelected(root.active || root.divisions[0])
            }
            Button { width: 48; height: 48; text: '›'; enabled: root.divisions.length > 0
              background: Rectangle { radius: 24; color: graphite.paper }
              contentItem: Text { text: parent.text; color: graphite.ink; font.pixelSize: 23; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
              onClicked: if (root.divisions.length) root.divisionSelected(root.active || root.divisions[0])
            }
          }
        }
      }
      Row { width: parent.width; spacing: 9
        Repeater { model: [{label:'PLANTS RECORDED', value:root.plantsToday}, {label:'WAITING TO SEND', value:root.queueCount}, {label:'DIVISIONS', value:root.assignedCount}]
          delegate: Rectangle { required property var modelData; width: (parent.width - 18) / 3; height: 93; radius: 19; color: graphite.paper; border.color: graphite.line
            Column { anchors.fill: parent; anchors.margins: 12; spacing: 8
              Text { text: modelData.value; color: graphite.ink; font.pixelSize: 23; font.bold: true }
              Text { text: modelData.label; color: graphite.muted; font.pixelSize: 9; font.letterSpacing: 0.6; wrapMode: Text.Wrap; width: parent.width }
            }
          }
        }
      }
      Row { width: parent.width
        Text { text: 'Your divisions'; color: graphite.ink; font.pixelSize: 20; font.bold: true }
        Item { width: parent.width - 140; height: 1 }
        ToolButton { text: '↻'; onClicked: root.refreshRequested() }
      }
      Repeater { model: root.divisions
        delegate: Button { required property var modelData; width: content.width; height: divisionCard.implicitHeight + 28; padding: 0
          background: Rectangle { radius: 22; color: graphite.paper; border.color: graphite.line }
          contentItem: Column { id: divisionCard; anchors.fill: parent; anchors.margins: 16; spacing: 7
            Row { width: parent.width; spacing: 8
              Column { width: parent.width - status.width - 8; spacing: 3
                Text { text: modelData.title; color: graphite.ink; font.pixelSize: 17; font.bold: true; elide: Text.ElideRight; width: parent.width }
                Text { text: modelData.subtitle || 'Assigned field'; color: graphite.muted; font.pixelSize: 12 }
              }
              Rectangle { id: status; radius: 13; width: label.implicitWidth + 18; height: 28; color: modelData.badge === 'In progress' ? graphite.leafSoft : modelData.badge === 'Sent back' ? '#f9e8e5' : '#f0efe9'
                Text { id: label; anchors.centerIn: parent; text: modelData.badge; color: modelData.badge === 'Sent back' ? graphite.coral : modelData.badge === 'In progress' ? graphite.leafDeep : graphite.ink2; font.pixelSize: 11; font.bold: true }
              }
            }
            Text { visible: modelData.due_label.length > 0; text: modelData.due_label; color: graphite.muted; font.pixelSize: 11 }
            Row { visible: modelData.forms && modelData.forms.length > 0; spacing: 5; Repeater { model: modelData.forms || []; delegate: Rectangle { required property var modelData; width: chip.implicitWidth + 16; height: 26; radius: 13; color: graphite.ivory; border.color: graphite.line; Text { id: chip; anchors.centerIn: parent; text: modelData; color: graphite.ink2; font.pixelSize: 10 } } } }
            Text { visible: Number(modelData.total_count) > 0 && modelData.done_count !== undefined; text: Number(modelData.done_count || 0) + ' / ' + Number(modelData.total_count) + ' plants'; color: graphite.muted; font.pixelSize: 11 }
            ProgressBar { visible: root.progressByProject[modelData.project] !== undefined; width: parent.width; value: root.progressByProject[modelData.project] || 0 }
            Text { text: 'Open division      ›'; color: graphite.leafDeep; font.pixelSize: 12; font.bold: true }
          }
          onClicked: root.divisionSelected(modelData)
        }
      }
    }
    property bool refreshArmed: true
    onVerticalOvershootChanged: { if (verticalOvershoot < -80 && refreshArmed) { refreshArmed = false; root.refreshRequested(); } if (verticalOvershoot >= 0) refreshArmed = true }
  }
  BottomNav { anchors.bottom: parent.bottom; width: parent.width; graphite: root.graphite; current: 'today'; light: true; onNavigate: destination => root.navigationRequested(destination) }
  property bool progressAvailable: root.active && root.active.done_count !== undefined && Number(root.active.total_count) > 0
  property int progressDone: root.active && root.active.done_count !== undefined ? Number(root.active.done_count) : 0
  property int progressTotal: root.active && root.active.total_count !== undefined ? Number(root.active.total_count) : 0
}
