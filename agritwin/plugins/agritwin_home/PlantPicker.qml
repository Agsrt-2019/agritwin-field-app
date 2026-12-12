import QtQuick
import QtQuick.Controls
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property var plants: []
  property var chosen: null
  property var currentFix: null
  property var formLayers: []
  property double safeTop: 0
  property string selectedFormLayerId: root.formLayers.length ? String(root.formLayers[0].id || "") : ""
  property bool gateOpen: false
  property string outsideReason: ''
  property bool reasonShown: false
  property string trackedChosenId: ""
  onChosenChanged: { var id = root.chosen ? String(root.chosen.id) : ""; if (id !== root.trackedChosenId) { root.reasonShown = !!(root.chosen && Number(root.chosen.distance_m) > Number(root.chosen.radius_m)); if (reason) reason.text = ""; root.trackedChosenId = id; } }
  signal plantSelected(var plant)
  signal recordAnyway(string reason)
  signal recordRequested(var plant, string reason, string layerId)
  signal closed()
  Rectangle { anchors.fill: parent; color: graphite.paper; radius: 28; clip: true }
  Flickable { objectName: 'plantPickerSheet'
    anchors.fill: parent; contentWidth: width; contentHeight: sheetContent.implicitHeight + 36; clip: true; boundsBehavior: Flickable.StopAtBounds
    Column { id: sheetContent; width: parent.width - 36; x: 18; topPadding: 18; bottomPadding: 18; spacing: 8
    Rectangle { width: 38; height: 4; radius: 2; color: graphite.line; anchors.horizontalCenter: parent.horizontalCenter }
    Row { width: parent.width
      Column { width: parent.width - 54
        Text { text: 'Pick a plant'; color: graphite.ink; font.pixelSize: 23; font.bold: true }
        Text { text: root.plants.length ? 'Nearby plants' : 'No mapped plants nearby. You can still review your location.'; color: graphite.muted; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width }
      }
      ToolButton { width: 48; height: 48; icon.source: 'icons/ic_close_white_24dp_dark.svg'; icon.color: graphite.ink; icon.width: 24; icon.height: 24; onClicked: root.closed() }
    }
    Item { width: Math.min(parent.width, 180); height: root.plants.length ? 140 : 180; anchors.horizontalCenter: parent.horizontalCenter
      Canvas { anchors.fill: parent
        onPaint: {
          var c = getContext('2d'), cx = width / 2, cy = height / 2, scale = Math.min(width, height) / 2 - 14;
          c.clearRect(0, 0, width, height); c.strokeStyle = '#dfe3de'; c.lineWidth = 1;
          [2,5,10].forEach(function(m) { c.beginPath(); c.arc(cx,cy,scale*m/10,0,Math.PI*2); c.stroke(); });
          c.fillStyle = '#267b43'; c.beginPath(); c.arc(cx,cy,6,0,Math.PI*2); c.fill();
          (root.plants || []).forEach(function(p) { var bearing = p.bearing !== undefined ? p.bearing : 0; var q = FieldLogic.radarPlacement(p.distance_m, bearing, 10, Math.min(width,height), 14); var x = cx + (q.x - Math.min(width,height)/2), y = cy + (q.y - Math.min(width,height)/2), inRange = p.distance_m <= p.radius_m, selected = p.id === (root.chosen && root.chosen.id); c.beginPath(); c.arc(x,y,6,0,Math.PI*2); c.fillStyle = inRange ? '#267b43' : '#ffffff'; c.fill(); c.strokeStyle = selected ? '#78d894' : inRange ? '#267b43' : '#dfa34d'; c.lineWidth = selected ? 3 : 2; c.stroke(); });
        }
      }
      Text { x: parent.width / 2 + 20; y: parent.height / 2 - 24; text: '2 m'; color: graphite.muted; font.pixelSize: 9 }
      Text { x: parent.width / 2 + 48; y: parent.height / 2 - 42; text: '5 m'; color: graphite.muted; font.pixelSize: 9 }
      Text { x: parent.width / 2 + 74; y: parent.height / 2 - 69; text: '10 m'; color: graphite.muted; font.pixelSize: 9 }
      Repeater { model: root.plants
        delegate: MouseArea { required property var modelData; width: 28; height: 28
          x: { var q=FieldLogic.radarPlacement(modelData.distance_m,modelData.bearing || 0,10,Math.min(parent.width,parent.height),14); return parent.width/2 + q.x - Math.min(parent.width,parent.height)/2 - 14 }
          y: { var q=FieldLogic.radarPlacement(modelData.distance_m,modelData.bearing || 0,10,Math.min(parent.width,parent.height),14); return parent.height/2 + q.y - Math.min(parent.width,parent.height)/2 - 14 }
          onClicked: root.plantSelected(modelData)
        }
      }
    }
    ListView { id: list; width: parent.width; height: Math.max(90, Math.min(210, root.height - 450)); clip: true; spacing: 7; model: root.plants
      delegate: Button { required property var modelData; width: list.width; implicitHeight: plantRowContent.implicitHeight + 18; padding: 9
        background: Rectangle { radius: 17; color: root.chosen && root.chosen.id === modelData.id ? graphite.leafSoft : graphite.ivory; border.color: root.chosen && root.chosen.id === modelData.id ? graphite.leafDeep : graphite.line }
        contentItem: Item { id: plantRowContent; implicitHeight: plantDetails.implicitHeight
          Image { id: plantBearing; x: 0; width: 18; height: 18; source: 'icons/ic_compass_arrow_24dp_dark.svg'; rotation: modelData.bearing || 0; sourceSize.width: 20 * Screen.devicePixelRatio; sourceSize.height: 20 * Screen.devicePixelRatio; anchors.verticalCenter: parent.verticalCenter }
          Column { id: plantDetails; anchors.left: plantBearing.right; anchors.leftMargin: root.metrics.cardGap; anchors.right: plantDistance.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Text { text: modelData.id; color: graphite.ink; font.pixelSize: 15; font.bold: true; width: parent.width; elide: Text.ElideRight }
            Text { text: modelData.distance_m <= modelData.radius_m ? '● In range' : '○ Outside range'; color: modelData.distance_m <= modelData.radius_m ? graphite.leafDeep : graphite.amber; font.pixelSize: 11 }
            Text { visible: !!modelData.last_checked; text: 'Last checked ' + modelData.last_checked; color: graphite.muted; font.pixelSize: 9 }
          }
          Text { id: plantDistance; text: Math.round(modelData.distance_m) + ' m'; color: graphite.ink; font.pixelSize: 18; font.bold: true; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 55; elide: Text.ElideRight }
        }
        onClicked: root.plantSelected(modelData)
      }
    }
    ComboBox { visible: root.formLayers.length > 1; width: parent.width; height: 48; model: root.formLayers; textRole: 'name'; currentIndex: 0; onActivated: index => root.selectedFormLayerId = String(root.formLayers[index].id) }
    Row { width: parent.width; spacing: 4
      Button { text: 'Record anyway'; flat: true; width: parent.width; height: 48; visible: !!root.chosen && !root.gateOpen
        contentItem: Text { text: parent.text; color: graphite.leafDeep; font.pixelSize: 13; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: root.reasonShown = true
      }
    }
    TextField { id: reason; objectName: 'outsideReasonField'; visible: !!root.chosen && !root.gateOpen && root.reasonShown; width: parent.width; height: 48; leftPadding: 14; placeholderText: 'Reason (at least 3 characters)'; color: graphite.ink; background: Rectangle { radius: 14; color: graphite.ivory; border.color: graphite.line } }
    Button { width: parent.width; height: 50; text: root.chosen ? 'Record ' + root.chosen.id : 'Select a plant'; enabled: !!root.chosen && (root.gateOpen || reason.text.trim().length >= 3)
      background: Rectangle { radius: 25; color: parent.enabled ? graphite.leaf : '#b9c6ba' }
      contentItem: Text { text: parent.text; color: graphite.ink; font.pixelSize: 15; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
      onClicked: { var reasonValue = root.reasonShown ? reason.text.trim() : ''; root.recordRequested(root.chosen, reasonValue, root.selectedFormLayerId || (root.formLayers.length ? String(root.formLayers[0].id) : '')); if (reasonValue) { reason.text = ''; root.reasonShown = false; } }
    }
    }
  }
}
