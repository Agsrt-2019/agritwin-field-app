import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property var plants: []
  property var chosen: null
  property bool gateOpen: false
  property string outsideReason: ''
  signal plantSelected(var plant)
  signal recordAnyway(string reason)
  Rectangle { anchors.fill: parent; color: graphite.night }
  Column {
    anchors.fill: parent; anchors.margins: 18; spacing: 12
    Text { text: 'Choose a plant'; color: graphite.nightInk; font.pixelSize: 24; font.bold: true }
    Text { text: 'Plant radius includes the mapped crown and its configured buffer.'; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
    Repeater {
      model: root.plants
      delegate: Button {
        required property var modelData
        width: parent.width; text: modelData.id + ' · ' + Math.round(modelData.distance_m) + ' m' + (modelData.done ? ' · Recorded' : '')
        enabled: !modelData.done
        onClicked: root.plantSelected(modelData)
      }
    }
    Text { visible: !!root.chosen; text: root.chosen ? root.chosen.id + (root.gateOpen ? ' · Ready to record' : ' · Walk closer or enter a reason') : ''; color: root.gateOpen ? graphite.leaf : graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width }
    TextField { id: reason; visible: !!root.chosen && !root.gateOpen; width: parent.width; placeholderText: 'Reason (for example, fenced)'; color: graphite.nightInk }
    Button { visible: !!root.chosen && !root.gateOpen; enabled: reason.text.trim().length >= 3; text: 'Record anyway'; onClicked: { root.recordAnyway(reason.text.trim()); reason.text = ''; } }
  }
}
