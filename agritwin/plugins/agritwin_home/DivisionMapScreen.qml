import QtQuick
import QtQuick.Controls
import org.qfield
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var graphite
  property var divisions: []
  property var selected: null
  property bool ready: false
  property string statusText: 'Waiting for GPS…'
  property var plants: []
  property var formLayers: []
  property var returnedRecords: []
  property string sentBackMessage: ''
  property string fieldMessage: ''
  property var cleanedPath: []
  property var positionPoints: []
  property var mapSettings: null
  property double pathUntil: 0
  property var currentFix: null
  property var chosenPlant: null
  property bool plantGateOpen: false
  property string errorText: ''
  signal plantSelected(var plant)
  signal divisionSelected(var division)
  signal formRequested(var plant, string outsideReason, string layerId)
  signal finishRequested(var division)
  signal returnedRecordSelected(var record)
  signal sentBackRefreshRequested()
  signal backRequested()
  Rectangle { anchors.fill: parent; color: 'transparent' }
  Canvas {
    id: pathOverlay
    z: 5
    visible: root.visible
    width: parent.width; height: parent.height
    property var mapCanvasItem: iface.mapCanvas()
    function attachToMap() {
      mapCanvasItem = iface.mapCanvas();
      if (mapCanvasItem && parent !== mapCanvasItem) parent = mapCanvasItem;
      requestPaint();
    }
    Component.onCompleted: attachToMap()
    function screenPoint(lon, lat) {
      if (!root.mapSettings) return null;
      var projected = GeometryUtils.reprojectPoint(GeometryUtils.point(lon, lat), CoordinateReferenceSystemUtils.wgs84Crs(), root.mapSettings.destinationCrs);
      return root.mapSettings.coordinateToScreen(projected);
    }
    onPaint: {
      var ctx = getContext('2d'); ctx.clearRect(0, 0, width, height);
      function drawRings(value, color) {
        if (!Array.isArray(value) || !value.length) return;
        if (Array.isArray(value[0]) && typeof value[0][0] === 'number') {
          if (value.length < 3) return;
          var start = screenPoint(value[0][0], value[0][1]); if (!start) return;
          ctx.beginPath(); ctx.moveTo(start.x, start.y);
          for (var n = 1; n < value.length; n++) { var vertex = screenPoint(value[n][0], value[n][1]); if (vertex) ctx.lineTo(vertex.x, vertex.y); }
          ctx.closePath(); ctx.strokeStyle = color; ctx.lineWidth = 2; ctx.stroke(); return;
        }
        value.forEach(function (part) { drawRings(part, color); });
      }
      (root.divisions || []).forEach(function (division) { if (division.geometry) drawRings(division.geometry.coordinates, division === root.selected ? '#52c878' : '#8aa4a1'); });
      (root.plants || []).forEach(function (plant) {
        var marker = screenPoint(plant.lon, plant.lat); if (!marker) return;
        ctx.beginPath(); ctx.arc(marker.x, marker.y, plant.id === (root.chosenPlant && root.chosenPlant.id) ? 9 : 6, 0, Math.PI * 2);
        ctx.fillStyle = plant.done ? '#52c878' : plant.id === (root.chosenPlant && root.chosenPlant.id) ? '#4dabf7' : '#fa6b68'; ctx.fill();
      });
      if (root.currentFix) {
        var worker = screenPoint(root.currentFix.lon, root.currentFix.lat);
        if (worker) { ctx.beginPath(); ctx.arc(worker.x, worker.y, 7, 0, Math.PI * 2); ctx.fillStyle = '#ffffff'; ctx.fill(); ctx.strokeStyle = '#245ca6'; ctx.lineWidth = 3; ctx.stroke(); }
      }
      ctx.lineWidth = 4; ctx.strokeStyle = '#52c878';
      (root.cleanedPath || []).forEach(function (segment) {
        if (!segment || segment.length < 2) return;
        var first = screenPoint(segment[0][0], segment[0][1]); if (!first) return;
        ctx.beginPath(); ctx.moveTo(first.x, first.y);
        for (var i = 1; i < segment.length; i++) { var pt = screenPoint(segment[i][0], segment[i][1]); if (pt) ctx.lineTo(pt.x, pt.y); }
        ctx.stroke();
      });
      var tail = FieldLogic.pathTail(root.positionPoints || [], root.pathUntil, Date.now());
      ctx.strokeStyle = '#b6f2c7'; ctx.lineWidth = 3;
      for (var j = 1; j < tail.length; j += 2) {
        var pa = screenPoint(tail[j - 1].lon, tail[j - 1].lat), pb = screenPoint(tail[j].lon, tail[j].lat);
        if (pa && pb) { ctx.beginPath(); ctx.moveTo(pa.x, pa.y); ctx.lineTo(pb.x, pb.y); ctx.stroke(); }
      }
    }
  }
  Connections {
    target: root
    function onCleanedPathChanged() { pathOverlay.requestPaint(); }
    function onPositionPointsChanged() { pathOverlay.requestPaint(); }
    function onPathUntilChanged() { pathOverlay.requestPaint(); }
    function onMapSettingsChanged() { pathOverlay.attachToMap(); }
    function onCurrentFixChanged() { pathOverlay.requestPaint(); }
    function onPlantsChanged() { pathOverlay.requestPaint(); }
    function onDivisionsChanged() { pathOverlay.requestPaint(); }
    function onSelectedChanged() { pathOverlay.requestPaint(); }
    function onChosenPlantChanged() { pathOverlay.requestPaint(); }
  }
  Column {
    anchors.fill: parent; anchors.margins: 16; spacing: 10
    Row {
      width: parent.width; spacing: 8
      ToolButton { text: '‹ Today'; onClicked: root.backRequested() }
      Text { text: 'Field map'; color: graphite.nightInk; font.pixelSize: 23; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
      Item { width: Math.max(0, parent.width - 180); height: 1 }
      ToolButton { text: 'Sent back'; onClicked: sentBack.visible = true }
    }
    Rectangle { width: parent.width; height: 54; radius: graphite.radius; color: root.ready ? graphite.leafDeep : graphite.night2
      Text { anchors.fill: parent; anchors.margins: 12; verticalAlignment: Text.AlignVCenter; text: root.statusText; color: graphite.nightInk; font.bold: true; wrapMode: Text.Wrap }
    }
    Text { text: 'Assigned divisions'; color: graphite.nightMuted; font.pixelSize: 13 }
    ListView {
      width: parent.width; height: Math.min(150, parent.height * 0.23); spacing: 6; clip: true; model: root.divisions
      delegate: Button {
        required property var modelData
        width: ListView.view.width; text: (modelData.properties.label || modelData.properties.division_name || modelData.properties.division_id || 'Division') + ' · ' + (modelData.properties.status || 'Assigned')
        highlighted: root.selected && root.selected.properties.division_id === modelData.properties.division_id
        onClicked: { root.selected = modelData; root.divisionSelected(modelData); }
      }
    }
    PlantPicker { width: parent.width; height: Math.max(110, parent.height - 360); graphite: root.graphite; plants: root.plants; chosen: root.chosenPlant; gateOpen: root.plantGateOpen
      onPlantSelected: plant => root.plantSelected(plant)
      onRecordAnyway: reason => root.formRequested(root.chosenPlant, reason, '')
    }
    Text { text: 'Forms'; visible: root.formLayers.length > 0; color: graphite.nightMuted; font.pixelSize: 12 }
    Repeater {
      model: root.formLayers
      delegate: Button {
        required property var modelData
        width: parent.width; text: modelData.name; enabled: root.ready && ((root.plants.length === 0) || (!!root.chosenPlant && root.plantGateOpen))
        onClicked: root.formRequested(root.chosenPlant, '', modelData.id)
      }
    }
    Text { visible: root.fieldMessage.length > 0; text: root.fieldMessage; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width; font.pixelSize: 12 }
    Row { width: parent.width; spacing: 8
      Button { text: "I'm done"; enabled: !!root.selected; onClicked: finishConfirm.open() }
    }
    Text { visible: root.errorText.length > 0; text: root.errorText; color: graphite.coral; wrapMode: Text.Wrap; width: parent.width }
  }
  SentBackScreen { id: sentBack; anchors.fill: parent; visible: false; graphite: root.graphite; records: root.returnedRecords; message: root.sentBackMessage
    onRecordSelected: record => { sentBack.visible = false; root.returnedRecordSelected(record); }
    onRefreshRequested: root.sentBackRefreshRequested()
  }
  Dialog {
    id: finishConfirm; title: 'Finish division'; standardButtons: Dialog.Yes | Dialog.No
    contentItem: Text { text: 'Submit this division as complete?'; color: root.graphite.ink; padding: 18 }
    onAccepted: root.finishRequested(root.selected)
  }
}
