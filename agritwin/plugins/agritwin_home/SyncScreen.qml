import QtQuick
import QtQuick.Controls
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property var queue: []
  property bool sending: false
  property int unsentRecords: 0
  property bool online: false
  property bool autoSend: true
  property double safeTop: 0
  property double safeBottom: 0
  signal sendRequested()
  signal autoSendToggled(bool enabled)
  signal backRequested()
  signal navigationRequested(string destination)
  Rectangle { anchors.fill: parent; color: graphite.night
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mouse.accepted = true }
  }
  Flickable { anchors.fill: parent; contentHeight: content.implicitHeight + 110 + root.safeTop; clip: true
    Column { id: content; width: Math.max(0, parent.width - root.metrics.screenMargin * 2); anchors.horizontalCenter: parent.horizontalCenter; topPadding: root.safeTop + 20; spacing: root.metrics.cardGap
      Row { width: parent.width
        Text { text: 'Sync'; color: graphite.nightInk; font.pixelSize: 28; font.bold: true }
        Item { width: parent.width - 100; height: 1 }
        ToolButton { icon.source: 'icons/ic_arrow_left_white_24dp.svg'; icon.color: graphite.nightInk; icon.width: 24; icon.height: 24; onClicked: root.backRequested() }
      }
      Rectangle { width: parent.width; height: statusContent.implicitHeight + 40; radius: 28; color: graphite.night2; border.color: graphite.nightLine
        Column { id: statusContent; width: parent.width - 36; anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.top; anchors.topMargin: 20; spacing: root.metrics.cardGap
          Text { text: 'SYNC STATUS'; color: graphite.leaf; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.5 }
          Text { text: root.unsentRecords ? FieldLogic.syncStatusText(root.unsentRecords, false, root.online) : 'All records sent'; color: graphite.nightInk; font.pixelSize: 24; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
          Text { text: root.unsentRecords ? 'Saved on this phone. They are sent when you are connected.' : 'Every record on this phone has reached the farm.'; color: graphite.nightMuted; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width }
          Text { visible: root.queue.length > 0; text: root.queue.length + (root.queue.length === 1 ? ' position' : ' positions') + ' waiting to send'; color: graphite.nightMuted; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width }
          Rectangle { width: parent.width; height: 1; color: graphite.nightLine }
          Row { width: parent.width; height: 54
            Column { width: parent.width - 64; anchors.verticalCenter: parent.verticalCenter; spacing: 4
              Text { text: 'Send automatically'; color: graphite.nightInk; font.pixelSize: 14; font.bold: true }
              Text { text: 'Uploads when a connection is available'; color: graphite.nightMuted; font.pixelSize: 11 }
            }
            Switch { id: autoSendSwitch; width: 48; height: 48; checked: root.autoSend; onToggled: root.autoSendToggled(checked)
              indicator: Rectangle { width: 44; height: 26; radius: 13; anchors.centerIn: parent; color: autoSendSwitch.checked ? graphite.leafDeep : graphite.night3; border.color: autoSendSwitch.checked ? graphite.leaf : graphite.nightMuted
                Rectangle { width: 20; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter; x: autoSendSwitch.checked ? parent.width - width - 3 : 3; color: autoSendSwitch.checked ? graphite.night : graphite.nightMuted }
              }
            }
          }
          Button { width: parent.width; height: 52; text: root.sending ? 'Sending…' : 'Send now'; enabled: (root.queue.length > 0 || root.unsentRecords > 0) && !root.sending
            background: Rectangle { radius: 26; color: parent.enabled ? graphite.leaf : graphite.night3 }
            contentItem: Text { text: parent.text; color: parent.enabled ? graphite.night : graphite.nightMuted; font.pixelSize: 15; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            onClicked: root.sendRequested()
          }
        }
      }
      Rectangle { width: parent.width; radius: 22; color: graphite.night2; border.color: graphite.nightLine; height: copy.implicitHeight + 30
        Text { id: copy; anchors.fill: parent; anchors.margins: 16; text: 'ON THIS DEVICE\n\nField positions remain saved here while you work.'; color: graphite.nightMuted; font.pixelSize: 12; wrapMode: Text.Wrap }
      }
    }
  }
  BottomNav { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: root.safeBottom + root.metrics.cardGap; width: parent.width; graphite: root.graphite; current: 'sync'; onNavigate: destination => root.navigationRequested(destination) }
}
