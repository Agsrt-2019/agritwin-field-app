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
  property var guide: ({ state: 0, headline: '', line: '', primary: '', secondary: '', canRecord: false })
  property var metrics: Metrics {}
  property bool loading: false
  property string errorText: ''
  property double safeTop: 0
  property double safeBottom: 0
  property string greeting: FieldLogic.greeting(new Date().getHours())
  signal refreshRequested()
  signal divisionSelected(var division)
  signal navigateRequested(var division)
  signal signOutRequested()
  signal syncRequested()
  signal navigationRequested(string destination)
  Rectangle { anchors.fill: parent; color: graphite.ivory
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mouse.accepted = true }
  }
  Flickable { anchors.fill: parent; contentHeight: content.implicitHeight + 110 + root.safeTop + root.safeBottom; clip: true
    Column { id: content; width: Math.max(0, parent.width - root.metrics.screenMargin * 2); anchors.horizontalCenter: parent.horizontalCenter; topPadding: root.safeTop + root.metrics.screenMargin; spacing: root.metrics.sectionGap
      Row { width: parent.width; spacing: 10
        Rectangle { objectName: 'todayAvatar'; width: 48; height: 48; radius: 24; color: graphite.leafSoft; Text { anchors.centerIn: parent; text: root.workerName.length ? root.workerName.charAt(0).toUpperCase() : '?'; color: graphite.leafDeep; font.pixelSize: 19; font.bold: true } }
        Column { width: Math.max(0, parent.width - 48 - syncChip.width - 20); anchors.verticalCenter: parent.verticalCenter; spacing: 2
          Text { text: root.greeting; color: graphite.muted; font.pixelSize: 13 }
          Text { text: root.workerName || 'Your field day'; color: graphite.ink; font.pixelSize: 21; font.bold: true; elide: Text.ElideRight; width: parent.width }
        }
        SyncChip { id: syncChip; graphite: root.graphite; waiting: root.queueCount; onClicked: root.syncRequested() }
      }
      Text { visible: root.lastUpdated.length > 0; text: 'UPDATED ' + root.lastUpdated.toUpperCase(); color: graphite.muted; font.pixelSize: 10; font.letterSpacing: 1.2 }
      Rectangle { visible: root.loading; width: parent.width; implicitHeight: loadingContent.implicitHeight + root.metrics.cardPadding * 2; radius: 24; color: graphite.paper
        Column { id: loadingContent; anchors.centerIn: parent; spacing: root.metrics.cardGap
          BusyIndicator { running: root.loading; anchors.horizontalCenter: parent.horizontalCenter }
          Text { text: 'Loading your assignments…'; color: graphite.muted; font.pixelSize: 14 }
        }
      }
      Rectangle { visible: !root.loading && !!root.errorText; width: parent.width; height: errorContent.implicitHeight + 36; radius: 22; color: graphite.paper; border.color: graphite.line
        Column { id: errorContent; anchors.fill: parent; anchors.margins: 18; spacing: 10
          Text { text: root.errorText; color: graphite.ink; font.pixelSize: 14; wrapMode: Text.Wrap; width: parent.width }
          Button { text: 'Retry'; height: 48; leftPadding: 22; rightPadding: 22; background: Rectangle { radius: 24; color: graphite.leafSoft } contentItem: Text { text: parent.text; color: graphite.leafDeep; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter } onClicked: root.refreshRequested() }
        }
      }
      Rectangle { visible: !root.loading && !root.errorText && root.divisions.length === 0; width: parent.width; implicitHeight: emptyContent.implicitHeight + root.metrics.cardPadding * 2; radius: 24; color: graphite.paper; border.color: graphite.line
        Column { id: emptyContent; anchors.fill: parent; anchors.margins: root.metrics.cardPadding; spacing: root.metrics.cardGap
          Text { text: 'No division assigned right now'; color: graphite.ink; font.pixelSize: 20; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
          Text { text: 'Your supervisor will assign your next division here.'; color: graphite.muted; font.pixelSize: 14; wrapMode: Text.Wrap; width: parent.width }
          Button { text: 'Refresh'; height: 48; leftPadding: 22; rightPadding: 22; onClicked: root.refreshRequested(); background: Rectangle { radius: 24; color: graphite.leafSoft } }
        }
      }
      Rectangle { objectName: 'todayHeroCard'; visible: !root.loading && !root.errorText && root.divisions.length > 0; width: parent.width; implicitHeight: heroContent.implicitHeight + root.metrics.cardPadding * 2; radius: root.metrics.radiusLarge; color: graphite.night; clip: true
        Column { id: heroContent; anchors.fill: parent; anchors.margins: root.metrics.cardPadding; spacing: root.metrics.cardGap
          Text { text: root.active ? 'NOW  ·  ' + String(root.active.subtitle || '').toUpperCase() : 'YOUR NEXT FIELD TASK'; color: graphite.leaf; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.4 }
          Text { text: root.active ? String(root.active.title || 'Assigned division') : String(root.divisions.length ? (root.divisions[0].title || 'Assigned division') : 'Assigned division'); color: graphite.nightInk; font.pixelSize: 24; font.bold: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; width: parent.width }
          Text { visible: text.length > 0; text: root.guide.state > 5 ? (root.guide.state >= 9 ? String(root.guide.headline || '') + '\n' : '') + String(root.guide.line || '') : ''; color: graphite.nightMuted; font.pixelSize: 14; wrapMode: Text.Wrap; width: parent.width }
          Text { visible: root.divisions.length === 1 && !!root.active && String(root.active.due_label || '').length > 0; text: root.active ? String(root.active.due_label || '') : ''; color: graphite.nightMuted; font.pixelSize: 12; width: parent.width; wrapMode: Text.Wrap }
          Flow { visible: root.divisions.length === 1 && !!root.active && (root.active.forms || []).length > 0; width: parent.width; spacing: 6
            Repeater { model: root.active ? Math.min(3, (root.active.forms || []).length) : 0; delegate: Rectangle { required property int index; width: Math.min(150, heroFormText.implicitWidth + 20); height: 28; radius: 14; color: graphite.night3; border.color: graphite.nightLine
              Text { id: heroFormText; anchors.centerIn: parent; text: root.active && root.active.forms ? String(root.active.forms[index] || '') : ''; color: graphite.nightInk; font.pixelSize: 10; elide: Text.ElideRight; width: parent.width - 16; horizontalAlignment: Text.AlignHCenter }
            } }
            Text { visible: !!root.active && !!root.active.forms && root.active.forms.length > 3; text: root.active && root.active.forms ? '+' + (root.active.forms.length - 3) : ''; color: graphite.nightMuted; font.pixelSize: 11; height: 28; verticalAlignment: Text.AlignVCenter }
          }
          Row { visible: root.progressAvailable; width: parent.width; spacing: 10
            Canvas { id: progressRing; visible: root.progressAvailable; width: 54; height: 54
              onPaint: { var c=getContext('2d'); c.clearRect(0,0,width,height); c.lineWidth=4; c.strokeStyle='#526057'; c.beginPath(); c.arc(width/2,height/2,22,0,Math.PI*2); c.stroke(); if (root.progressTotal > 0) { c.strokeStyle='#78d894'; c.lineCap='round'; c.beginPath(); c.arc(width/2,height/2,22,-Math.PI/2,-Math.PI/2+Math.PI*2*Math.min(1,root.progressDone/root.progressTotal)); c.stroke(); } }
              Text { anchors.centerIn: parent; text: root.progressAvailable ? root.progressDone + '/' + root.progressTotal : '-'; color: graphite.leaf; font.pixelSize: 11; font.bold: true }
              Connections { target: root; function onProgressDoneChanged() { progressRing.requestPaint() } function onProgressTotalChanged() { progressRing.requestPaint() } }
            }
            Column { anchors.verticalCenter: parent.verticalCenter; spacing: 3
              Text { text: 'DIVISION PROGRESS'; color: graphite.nightMuted; font.pixelSize: 10; font.letterSpacing: 1 }
              Text { text: root.progressAvailable ? root.progressDone + ' of ' + root.progressTotal + ' plants' : 'Progress not available'; color: graphite.nightInk; font.pixelSize: 14 }
            }
          }
          Row { width: parent.width; spacing: 9
            Button { width: parent.width - 58; height: 48; text: [6,9,14].indexOf(root.guide.state) >= 0 ? 'Navigate' : [8,10,11,12,13].indexOf(root.guide.state) >= 0 ? 'Continue recording' : root.guide.state === 2 ? 'Start' : 'Open division'; enabled: root.divisions.length > 0
              background: Rectangle { radius: 24; color: graphite.paper }
              contentItem: Text { text: parent.text; color: graphite.ink; font.pixelSize: 14; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
              onClicked: if (root.divisions.length) { if ([6,9,14].indexOf(root.guide.state) >= 0) root.navigateRequested(root.active || root.divisions[0]); else root.divisionSelected(root.active || root.divisions[0]); }
            }
            Button { width: 48; height: 48; enabled: root.divisions.length > 0
              background: Rectangle { radius: 24; color: graphite.paper }
              contentItem: Item { Image { anchors.centerIn: parent; width: 24; height: 24; source: 'icons/ic_chevron_right_white_24dp_dark.svg'; sourceSize.width: 48 * Screen.devicePixelRatio; sourceSize.height: 48 * Screen.devicePixelRatio; smooth: false } }
              onClicked: if (root.divisions.length) root.divisionSelected(root.active || root.divisions[0])
            }
          }
        }
      }
      Row { objectName: 'todayMetricsRow'; visible: !root.loading && !root.errorText; width: parent.width; spacing: root.metrics.cardGap
        Repeater { model: [{label:'PLANTS RECORDED', value:root.progressAvailable ? root.progressDone : '–'}, {label:'WAITING TO SEND', value:root.queueCount}, {label:'DIVISIONS', value:root.assignedCount}]
          delegate: Rectangle { required property var modelData; width: (parent.width - root.metrics.cardGap * 2) / 3; implicitHeight: tileContent.implicitHeight + 24; radius: 19; color: graphite.paper; border.color: graphite.line
            Column { id: tileContent; anchors.fill: parent; anchors.margins: 12; spacing: 8
              Text { text: modelData.value; color: graphite.ink; font.pixelSize: 23; font.bold: true; width: parent.width; elide: Text.ElideRight }
              Text { text: modelData.label; color: graphite.muted; font.pixelSize: 9; font.letterSpacing: 0.6; wrapMode: Text.Wrap; width: parent.width }
            }
          }
        }
      }
      Column { id: divisionsSection; objectName: 'todayDivisionSection'; width: parent.width; spacing: 20
      Row { objectName: 'todayDivisionHeadingRow'; width: parent.width
        Text { id: divisionsTitle; objectName: 'divisionsTitle'; visible: root.divisions.length > 1; text: 'Your divisions'; color: graphite.ink; font.pixelSize: 20; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
        Item { width: Math.max(0, parent.width - divisionsTitle.implicitWidth - refreshButton.width + 12); height: 1 }
        ToolButton { id: refreshButton; objectName: 'todayRefresh'; visible: divisionsTitle.visible; width: 48; height: 48; anchors.verticalCenter: parent.verticalCenter; onClicked: root.refreshRequested(); icon.source: 'icons/ic_refresh_black_24dp_dark.svg'; icon.color: graphite.ink; icon.width: 24; icon.height: 24 }
      }
      Repeater { model: root.divisions.length > 1 ? root.divisions : []
        delegate: Button { required property var modelData; objectName: 'divisionCard'; width: content.width; implicitHeight: divisionCard.implicitHeight + root.metrics.cardPadding * 2 + 20; padding: 0
          background: Rectangle { radius: 22; color: graphite.paper; border.color: graphite.line }
          contentItem: Column { id: divisionCard; objectName: 'divisionCardContent'; anchors.fill: parent; anchors.margins: root.metrics.cardPadding; spacing: 8
            Row { width: parent.width; spacing: 8
              Column { width: parent.width - status.width - 8; spacing: 3
                Text { text: modelData.title || 'Assigned division'; color: graphite.ink; font.pixelSize: 17; font.bold: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; width: parent.width }
                Text { text: modelData.subtitle || 'Assigned field'; color: graphite.muted; font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; width: parent.width }
              }
              Rectangle { id: status; radius: 13; width: label.implicitWidth + 18; height: 28; color: modelData.badge === 'In progress' ? graphite.leafSoft : modelData.badge === 'Sent back' ? '#f9e8e5' : '#f0efe9'
                Text { id: label; anchors.centerIn: parent; text: modelData.badge || 'To do'; color: modelData.badge === 'Sent back' ? graphite.coral : modelData.badge === 'In progress' ? graphite.leafDeep : graphite.ink2; font.pixelSize: 11; font.bold: true }
              }
            }
            Text { visible: String(modelData.due_label || '').length > 0; text: modelData.due_label || ''; color: graphite.muted; font.pixelSize: 11 }
            Flow { id: formChipFlow; objectName: 'divisionFormChips'; property var formNames: modelData.forms || []; visible: formNames.length > 0; width: parent.width; spacing: 6
              Repeater { objectName: 'divisionFormChipRepeater'; model: Math.min(2, (modelData.forms || []).length); delegate: Rectangle {
                required property int index
                property string chipName: String(formChipFlow.formNames[index] || '')
                objectName: 'formChip'; width: Math.min(Math.max(52, chipText.implicitWidth + 16), Math.max(52, (parent.width - 12) / 3)); height: 28; radius: 14; color: graphite.ivory; border.color: graphite.line
                Text { id: chipText; anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; text: parent.chipName; color: graphite.ink2; font.pixelSize: 10; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; width: parent.width - 16 }
              } }
              Repeater { model: formChipFlow.formNames.length > 2 ? 1 : 0; delegate: Rectangle {
                objectName: 'formChip'; width: Math.min(64, Math.max(52, (parent.width - 12) / 3)); height: 28; radius: 14; color: graphite.ivory; border.color: graphite.line
                Text { anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; text: '+' + (formChipFlow.formNames.length - 2); color: graphite.ink2; font.pixelSize: 10; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
              } }
            }
            Text { visible: Number(modelData.total_count) > 0 && modelData.done_count !== undefined; text: Number(modelData.done_count || 0) + ' / ' + Number(modelData.total_count) + ' plants'; color: graphite.muted; font.pixelSize: 11 }
            ProgressBar { visible: Number(modelData.total_count) > 0 && modelData.done_count !== undefined; width: parent.width; value: Math.max(0, Math.min(1, Number(modelData.done_count || 0) / Number(modelData.total_count))) }
            ProgressBar { visible: !(Number(modelData.total_count) > 0 && modelData.done_count !== undefined) && root.progressByProject[modelData.project] !== undefined; width: parent.width; value: root.progressByProject[modelData.project] || 0 }
            Row { spacing: 5
              Text { text: 'Open division'; color: graphite.leafDeep; font.pixelSize: 12; font.bold: true }
              Image { width: 14; height: 14; source: 'icons/ic_chevron_right_white_24dp_dark.svg'; sourceSize.width: 14 * Screen.devicePixelRatio; sourceSize.height: 14 * Screen.devicePixelRatio }
            }
          }
          onClicked: root.divisionSelected(modelData)
        }
      }
      }
    }
    property bool refreshArmed: true
    onVerticalOvershootChanged: { if (verticalOvershoot < -80 && refreshArmed) { refreshArmed = false; root.refreshRequested(); } if (verticalOvershoot >= 0) refreshArmed = true }
  }
  BottomNav { objectName: 'bottomNav'; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: root.safeBottom + root.metrics.cardGap; width: parent.width; graphite: root.graphite; current: 'today'; light: true; onNavigate: destination => root.navigationRequested(destination) }
  property bool progressAvailable: root.active && root.active.done_count !== undefined && Number(root.active.total_count) > 0
  property int progressDone: root.active && root.active.done_count !== undefined ? Number(root.active.done_count) : 0
  property int progressTotal: root.active && root.active.total_count !== undefined ? Number(root.active.total_count) : 0
}
