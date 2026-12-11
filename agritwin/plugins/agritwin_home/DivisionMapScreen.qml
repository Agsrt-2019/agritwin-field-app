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
  property var positionSource: null
  property int queueLength: 0
  property bool positionCollapsed: false
  property var positionRows: []
  property string accuracyText: "—"
  property string divisionName: root.selected ? String(root.selected.properties.label || root.selected.properties.division_name || root.selected.properties.division_id || "Division") : ""
  property int doneCount: root.selected && root.selected.properties.done_count !== undefined ? Number(root.selected.properties.done_count) : 0
  property int totalCount: root.selected && root.selected.properties.plants ? root.selected.properties.plants.length : 0
  property int nearbyCount: root.plants.length
  signal syncRequested()
  signal plantPickerRequested()
  signal navigationRequested(string destination)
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
  Component.onCompleted: {
    root.positionCollapsed = !!settings.value("agritwin/position_collapsed", false);
    root.refreshPositionRows();
  }
  function refreshPositionRows() {
    var source = root.positionSource, info = source && source.positionInformation;
    function fmt(valid, value, suffix) { return valid ? Number(value).toFixed(suffix === " m" ? 0 : 5) + suffix : "—"; }
    var rows = [
      {label:"LAT / LON", value: info && info.latitudeValid && info.longitudeValid ? Number(info.latitude).toFixed(5) + ", " + Number(info.longitude).toFixed(5) : "—"},
      {label:"ACCURACY", value: info ? fmt(info.haccValid, info.hacc, " m") : "—"},
      {label:"ALTITUDE", value: info ? fmt(info.altitudeValid, info.altitude, " m") : "—"},
      {label:"SPEED", value: info ? fmt(info.speedValid, info.speed, " m/s") : "—"},
      {label:"HEADING", value: info ? fmt(info.directionValid, info.direction, "°") : "—"},
      {label:"SATELLITES", value: info && info.satellitesInUseValid ? String(info.satellitesInUse) : "—"}
    ];
    root.positionRows = rows;
    root.accuracyText = info && info.haccValid ? String(Math.round(info.hacc)) + " m" : "—";
  }
  Timer { interval: 1000; repeat: true; running: root.visible; onTriggered: root.refreshPositionRows() }
  Rectangle { anchors.fill: parent; color: "transparent"; enabled: false }
  Column {
    anchors.fill: parent; anchors.margins: 14; spacing: 10
    Row { width: parent.width; spacing: 8
      Rectangle { width: Math.min(parent.width - sync.width - 10, 270); height: 48; radius: 24; color: graphite.night; border.color: graphite.nightLine
        Row { anchors.fill: parent; anchors.leftMargin: 14; spacing: 8
          Rectangle { width: 9; height: 9; radius: 5; color: root.ready ? graphite.leaf : root.statusText.indexOf('GPS') >= 0 ? graphite.coral : graphite.amber; anchors.verticalCenter: parent.verticalCenter }
          Text { text: root.statusText.toUpperCase(); color: graphite.nightInk; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.5; elide: Text.ElideRight; width: parent.width - 34; anchors.verticalCenter: parent.verticalCenter }
        }
      }
      Item { width: Math.max(0, parent.width - sync.width - 280); height: 1 }
      SyncChip { id: sync; graphite: root.graphite; waiting: root.queueLength; onClicked: root.syncRequested() }
    }
    Rectangle { width: Math.min(parent.width, 290); height: root.positionCollapsed ? 48 : 142; radius: 18; color: "#e91b1f22"; border.color: "#514a43"
      Column { anchors.fill: parent; anchors.margins: 11; spacing: 8
        Row { width: parent.width
          Text { text: "POSITION"; color: graphite.nightInk; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1; anchors.verticalCenter: parent.verticalCenter }
          Item { width: parent.width - 98; height: 1 }
          ToolButton { width: 48; height: 48; text: root.positionCollapsed ? "⌄" : "⌃"; onClicked: { root.positionCollapsed = !root.positionCollapsed; settings.setValue("agritwin/position_collapsed", root.positionCollapsed); } }
        }
        Grid { visible: !root.positionCollapsed; columns: 2; columnSpacing: 16; rowSpacing: 6
          Repeater { model: root.positionRows
            delegate: Column { required property var modelData; width: 119; spacing: 1
              Text { text: modelData.label; color: graphite.nightMuted; font.pixelSize: 9 }
              Text { text: modelData.value; color: graphite.nightInk; font.pixelSize: 11; font.bold: true; elide: Text.ElideRight; width: parent.width }
            }
          }
        }
      }
    }
    Item { width: 1; height: Math.max(0, parent.height - 395) }
    Rectangle { width: parent.width; height: bottomCard.implicitHeight + 34; radius: 28; color: graphite.night2; border.color: graphite.nightLine
      Column { id: bottomCard; anchors.fill: parent; anchors.margins: 17; spacing: 11
        Row { width: parent.width
          Column { width: parent.width - count.width - 8; spacing: 3
            Text { text: root.selected ? root.divisionName.toUpperCase() : "ASSIGNED DIVISION"; color: graphite.leaf; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.3; elide: Text.ElideRight; width: parent.width }
            Text { text: root.selected ? root.doneCount + " / " + root.totalCount : "Choose a division"; color: graphite.nightInk; font.pixelSize: 29; font.bold: true }
          }
          Text { id: count; text: "PLANTS"; color: graphite.nightMuted; font.pixelSize: 10; anchors.verticalCenter: parent.verticalCenter }
        }
        ProgressBar { width: parent.width; value: root.totalCount > 0 ? root.doneCount / root.totalCount : 0
          background: Rectangle { implicitHeight: 5; radius: 3; color: graphite.night3 }
          contentItem: Item { Rectangle { width: parent.width * parent.parent.visualPosition; height: 5; radius: 3; color: graphite.leaf } }
        }
        Row { width: parent.width; spacing: 8
          Rectangle { width: (parent.width - 8) / 2; height: 44; radius: 14; color: graphite.night3; Text { anchors.centerIn: parent; text: "●  " + root.nearbyCount + " nearby"; color: graphite.nightInk; font.pixelSize: 12 } }
          Rectangle { width: (parent.width - 8) / 2; height: 44; radius: 14; color: graphite.night3; Text { anchors.centerIn: parent; text: "◎  ±" + root.accuracyText + " GPS"; color: graphite.nightInk; font.pixelSize: 12 } }
        }
        Row { width: parent.width; spacing: 9
          Button { width: parent.width - 61; height: 49; text: "Record here"; enabled: root.ready && !!root.selected
            background: Rectangle { radius: 25; color: graphite.leaf }
            contentItem: Text { text: parent.text; color: graphite.night; font.pixelSize: 15; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            onClicked: { root.plantPickerRequested(); picker.visible = true; }
          }
          Button { width: 52; height: 49; text: "✓"; enabled: !!root.selected
            background: Rectangle { radius: 25; color: "transparent"; border.color: graphite.nightMuted }
            contentItem: Text { text: parent.text; color: graphite.nightInk; font.pixelSize: 19; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            onClicked: finishConfirm.open()
          }
        }
        Row { width: parent.width; spacing: 8
          ToolButton { text: "‹ Today"; onClicked: root.backRequested() }
          Item { width: parent.width - 210; height: 1 }
          ToolButton { text: "Sent back"; onClicked: sentBack.visible = true }
        }
        Text { visible: root.fieldMessage.length > 0; text: root.fieldMessage; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width; font.pixelSize: 11 }
      }
    }
  }
  Rectangle { anchors.fill: parent; color: "#80000000"; visible: picker.visible; z: 20; MouseArea { anchors.fill: parent; onClicked: picker.visible = false } }
  PlantPicker { id: picker; z: 21; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Math.min(parent.height * 0.88, 690); visible: false; graphite: root.graphite; plants: root.plants; chosen: root.chosenPlant; gateOpen: root.plantGateOpen; currentFix: root.currentFix; formLayers: root.formLayers
    onClosed: visible = false
    onPlantSelected: plant => root.plantSelected(plant)
    onRecordRequested: (plant, reason, layerId) => { root.formRequested(plant, reason, layerId); if (reason.length === 0) picker.visible = false }
  }
  BottomNav { z: 15; anchors.bottom: parent.bottom; width: parent.width; graphite: root.graphite; current: 'map'; onNavigate: destination => root.navigationRequested(destination) }
  SentBackScreen { id: sentBack; anchors.fill: parent; visible: false; graphite: root.graphite; records: root.returnedRecords; message: root.sentBackMessage
    onRecordSelected: record => { sentBack.visible = false; root.returnedRecordSelected(record); }
    onRefreshRequested: root.sentBackRefreshRequested()
  }
  Dialog {
    id: finishConfirm; width: 320; title: 'Finish division'; standardButtons: Dialog.Yes | Dialog.No
    contentItem: Text { text: 'Submit this division as complete?'; color: root.graphite.ink; padding: 18 }
    onAccepted: root.finishRequested(root.selected)
  }
}
