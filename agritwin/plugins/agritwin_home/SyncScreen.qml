import QtQuick
import QtQuick.Controls
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var graphite
  property var queue: []
  property bool sending: false
  property bool online: false
  property bool autoSend: true
  signal sendRequested()
  signal autoSendToggled(bool enabled)
  signal backRequested()
  signal navigationRequested(string destination)
  Rectangle { anchors.fill: parent; color: graphite.night }
  Flickable { anchors.fill: parent; contentHeight: content.implicitHeight + 110; clip: true
    Column { id: content; width: parent.width - 36; anchors.horizontalCenter: parent.horizontalCenter; topPadding: 30; spacing: 16
      Row { width: parent.width
        Text { text: 'Sync'; color: graphite.nightInk; font.pixelSize: 28; font.bold: true }
        Item { width: parent.width - 100; height: 1 }
        ToolButton { text: '‹'; onClicked: root.backRequested() }
      }
      Rectangle { width: parent.width; radius: 28; color: graphite.night2; border.color: graphite.nightLine
        Column { width: parent.width - 36; anchors.horizontalCenter: parent.horizontalCenter; topPadding: 20; bottomPadding: 20; spacing: 14
          Text { text: 'SYNC STATUS'; color: graphite.leaf; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.5 }
          Text { text: FieldLogic.syncStatusText(root.queue.length, root.sending, root.online); color: graphite.nightInk; font.pixelSize: 25; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
          Text { text: root.queue.length ? 'Your records are saved on this device and ready to send.' : 'Everything is up to date.'; color: graphite.nightMuted; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width }
          Repeater { model: root.queue
            delegate: Rectangle { required property var modelData; width: parent.width; height: 64; radius: 15; color: graphite.night3
              Row { anchors.fill: parent; anchors.margins: 12; spacing: 10
                Text { text: '✓'; color: graphite.leaf; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter }
                Column { width: parent.width - 90; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                  Text { text: 'Position recorded'; color: graphite.nightInk; font.pixelSize: 13; font.bold: true }
                  Text { text: modelData.lat !== undefined && modelData.lon !== undefined ? Number(modelData.lat).toFixed(5) + ', ' + Number(modelData.lon).toFixed(5) : 'Field record'; color: graphite.nightMuted; font.pixelSize: 11 }
                }
                Text { text: 'Waiting'; color: graphite.amber; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
              }
            }
          }
          Text { visible: root.queue.length === 0; text: 'No queued position records'; color: graphite.nightMuted; font.pixelSize: 13 }
          Rectangle { width: parent.width; height: 1; color: graphite.nightLine }
          Row { width: parent.width; height: 54
            Column { width: parent.width - 64; anchors.verticalCenter: parent.verticalCenter; spacing: 4
              Text { text: 'Send automatically'; color: graphite.nightInk; font.pixelSize: 14; font.bold: true }
              Text { text: 'Uploads when a connection is available'; color: graphite.nightMuted; font.pixelSize: 11 }
            }
            Switch { checked: root.autoSend; onToggled: root.autoSendToggled(checked) }
          }
          Button { width: parent.width; height: 52; text: root.sending ? 'Sending…' : 'Send now'; enabled: root.queue.length > 0 && !root.sending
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
  BottomNav { anchors.bottom: parent.bottom; width: parent.width; graphite: root.graphite; current: 'sync'; onNavigate: destination => root.navigationRequested(destination) }
}
