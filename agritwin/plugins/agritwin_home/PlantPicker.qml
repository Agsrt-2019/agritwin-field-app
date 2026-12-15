import QtQuick
import QtQuick.Controls
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property var plants: []
  property var allPlants: []
  property var plantRows: []
  property var chosen: null
  property var currentFix: null
  property var formLayers: []
  property double safeTop: 0
  property double safeBottom: 0
  property bool gateOpen: false
  property bool reasonShown: false
  property var orderedAt: null
  property bool pressing: false
  property int radarSize: 160
  readonly property real desiredHeight: sheetBody.implicitHeight
  readonly property bool outsideReasonMode: reasonShown && !!chosen
  signal plantSelected(var plant)
  signal recordAnyway(string reason)
  signal recordRequested(var plant, string reason, string layerId)
  signal closed()

  function shortPlantName(id) {
    var name = String(id || 'Tree');
    return name.replace(/^[^-]+-/, '');
  }
  function selectPlant(plant) {
    if (!plant || plant.done) return;
    root.plantSelected(plant);
    root.closed();
  }
  function refreshRows() {
    if (!root.visible || root.outsideReasonMode) return;
    var updated = FieldLogic.snapshotPlantRows(root.allPlants, root.plantRows);
    var rowsChanged = updated.some(function (row, i) { return row.done && !root.plantRows[i].done; });
    if (!FieldLogic.plantListShouldReorder(root.orderedAt, root.currentFix, root.pressing, rowsChanged)) {
      root.plantRows = updated;
      return;
    }
    orderNow();
  }
  function orderNow() {
    root.plantRows = (root.plants || []).slice();
    root.orderedAt = root.currentFix ? { lat: Number(root.currentFix.lat), lon: Number(root.currentFix.lon) } : null;
  }
  onVisibleChanged: if (visible) { reason.text = ''; root.pressing = false; root.orderNow(); }
  // plants is the last thing the app updates for a new position, so everything else is current by now.
  onPlantsChanged: refreshRows()

  Rectangle { anchors.fill: parent; color: graphite.night2; radius: 28; border.color: graphite.nightLine; clip: true }
  Flickable {
    id: sheet; objectName: 'plantPickerSheet'
    anchors.fill: parent; contentWidth: width; contentHeight: sheetBody.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
    Column {
      id: sheetBody; x: 20; width: parent.width - 40; topPadding: 20; bottomPadding: 20; spacing: 12
      Row {
        width: parent.width; height: 48; spacing: 8
        Column {
          width: parent.width - closeButton.width - 8; anchors.verticalCenter: parent.verticalCenter; spacing: 2
          Text { text: root.outsideReasonMode ? 'Can’t reach this tree?' : 'Choose a tree'; color: graphite.nightInk; font.pixelSize: 22; font.bold: true; width: parent.width; elide: Text.ElideRight }
          Text { text: root.outsideReasonMode ? root.shortPlantName(root.chosen.id) : 'Nearest to you'; color: graphite.nightMuted; font.pixelSize: 13; width: parent.width; elide: Text.ElideRight }
        }
        ToolButton {
          id: closeButton; objectName: 'plantPickerClose'; width: 48; height: 48
          icon.source: 'icons/ic_close_white_24dp_dark.svg'; icon.color: graphite.nightInk; icon.width: 24; icon.height: 24
          onClicked: root.closed()
        }
      }
      Item {
        visible: !root.outsideReasonMode
        width: Math.min(parent.width, root.radarSize); height: width; anchors.horizontalCenter: parent.horizontalCenter
        Canvas {
          id: radarCanvas; objectName: 'plantPickerRadar'; width: parent.width; height: parent.height
          onPaint: {
            var c = getContext('2d'), size = Math.min(width, height), cx = size / 2, cy = size / 2, radius = size / 2 - 14;
            c.clearRect(0, 0, width, height); c.strokeStyle = '#59635c'; c.lineWidth = 1;
            [0.2, 0.5, 1].forEach(function (ratio) { c.beginPath(); c.arc(cx, cy, radius * ratio, 0, Math.PI * 2); c.stroke(); });
            (root.plantRows || []).forEach(function (plant) {
              var bearing = Number(plant.bearing) || 0, p = FieldLogic.radarPlacement(plant.distance_m, bearing, 10, size, 14);
              var selected = root.chosen && String(plant.id) === String(root.chosen.id), done = !!plant.done;
              c.beginPath(); c.arc(p.x, p.y, selected ? 7 : 5, 0, Math.PI * 2);
              c.fillStyle = done ? '#718078' : Number(plant.distance_m) <= Number(plant.radius_m) ? '#78d894' : '#ffffff'; c.fill();
              c.strokeStyle = selected ? '#78d894' : '#173423'; c.lineWidth = selected ? 3 : 1.5; c.stroke();
            });
          }
          Connections { target: root; function onPlantRowsChanged() { radarCanvas.requestPaint(); } function onChosenChanged() { radarCanvas.requestPaint(); } function onRadarSizeChanged() { radarCanvas.requestPaint(); } }
          onWidthChanged: requestPaint()
          onHeightChanged: requestPaint()
        }
        Repeater {
          model: (root.plantRows || []).length
          delegate: MouseArea {
            required property int index
            property var modelData: (root.plantRows || [])[index] || ({})
            property var pressedPlant: null
            width: 44; height: 44
            property var placement: FieldLogic.radarPlacement(modelData.distance_m, modelData.bearing || 0, 10, root.radarSize, 14)
            x: parent.width / 2 + placement.x - root.radarSize / 2 - width / 2
            y: parent.height / 2 + placement.y - root.radarSize / 2 - height / 2
            enabled: !modelData.done
            onPressed: pressedPlant = modelData
            onPressedChanged: root.pressing = pressed
            onClicked: root.selectPlant(pressedPlant || modelData)
          }
        }
      }
      ListView {
        id: treeList; objectName: 'plantPickerTreeList'; width: parent.width
        visible: !root.outsideReasonMode
        height: contentHeight; interactive: false
        clip: true; spacing: 6; model: Math.min(5, (root.plantRows || []).length)
        delegate: Button {
          required property int index
          property var modelData: (root.plantRows || [])[index] || ({})
          property var pressedPlant: null
          objectName: 'plantPickerTreeRow'
          width: treeList.width; height: 60; enabled: !modelData.done; padding: 0
          background: Rectangle { radius: 18; color: modelData.done ? graphite.night3 : graphite.night; border.color: root.chosen && String(root.chosen.id) === String(modelData.id) ? graphite.leaf : graphite.nightLine }
          contentItem: Item {
            Image { id: bearingArrow; anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; source: 'icons/ic_compass_arrow_24dp.svg'; rotation: Number(modelData.bearing) || 0; sourceSize.width: 40; sourceSize.height: 40 }
            Column {
              anchors.left: bearingArrow.right; anchors.leftMargin: 10; anchors.right: rowDistance.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 3
              Text { text: root.shortPlantName(modelData.id); color: graphite.nightInk; font.pixelSize: 14; font.bold: true; width: parent.width; elide: Text.ElideRight }
              Text { text: modelData.done ? '✓  Recorded' : Number(modelData.distance_m) <= Number(modelData.radius_m) ? '●  You can record here' : '●  Walk closer'; color: modelData.done ? graphite.nightMuted : Number(modelData.distance_m) <= Number(modelData.radius_m) ? graphite.leaf : graphite.amber; font.pixelSize: 11; width: parent.width; elide: Text.ElideRight }
            }
            Text { id: rowDistance; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: 58; horizontalAlignment: Text.AlignRight; text: Number(modelData.distance_m) < 10 ? Number(modelData.distance_m).toFixed(1) + ' m' : Math.round(Number(modelData.distance_m)) + ' m'; color: graphite.nightInk; font.pixelSize: 14; font.bold: true; elide: Text.ElideRight }
          }
          onPressed: pressedPlant = modelData
          onPressedChanged: root.pressing = pressed
          onClicked: root.selectPlant(pressedPlant || modelData)
        }
      }
      Column {
        visible: root.outsideReasonMode; width: parent.width; spacing: 10
        Text { text: 'Tell us why you cannot reach it'; color: graphite.nightMuted; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width }
        TextField {
          id: reason; objectName: 'outsideReasonField'; width: parent.width; height: 48; leftPadding: 14
          placeholderText: 'Reason (at least 3 characters)'; color: graphite.nightInk; placeholderTextColor: graphite.nightMuted
          background: Rectangle { radius: 14; color: graphite.night; border.color: graphite.nightLine }
          onActiveFocusChanged: if (activeFocus) Qt.callLater(function () { sheet.contentY = Math.max(0, sheet.contentHeight - sheet.height); })
        }
        Button {
          objectName: 'outsideReasonContinue'; width: parent.width; height: 48; text: 'Continue'; enabled: reason.text.trim().length >= 3
          background: Rectangle { radius: 24; color: parent.enabled ? graphite.leaf : graphite.night3 }
          contentItem: Text { text: parent.text; color: parent.enabled ? graphite.night : graphite.nightMuted; font.pixelSize: 14; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
          onClicked: { root.recordAnyway(reason.text.trim()); root.recordRequested(root.chosen, reason.text.trim(), ''); root.closed(); }
        }
      }
    }
  }
}
