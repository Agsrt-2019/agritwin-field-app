import QtQuick
import QtQuick.Controls
import org.qfield
import "field_logic.js" as FieldLogic

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property double safeTop: 0
  property double safeBottom: 0
  property var divisions: []
  property var selected: null
  property bool ready: false
  property var guide: ({ state: 5, headline: 'Finding your location', line: 'Stand in the open for a clear signal', primary: '', secondary: '', canRecord: false })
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
  property bool sentBackOpen: sentBack.visible
  readonly property real mapViewportTop: Math.max(mapTopControls.y + mapTopControls.height, root.safeTop + 74 + root.metrics.touch * 3 + root.metrics.cardGap * 2)
  readonly property real mapViewportBottom: bottomPanel.y
  property var positionRows: []
  property string accuracyText: "-"
  property string divisionName: root.selected ? String(root.selected.properties.division_label || root.selected.properties.label || root.selected.properties.division_name || root.selected.properties.division_id || "Division") : ""
  property int doneCount: root.selected && root.selected.properties.done_count !== undefined ? Number(root.selected.properties.done_count) : 0
  property int totalCount: root.selected && root.selected.properties.plants ? root.selected.properties.plants.length : 0
  property int nearbyCount: root.plants.length
  signal syncRequested()
  signal plantPickerRequested()
  signal navigationRequested(string destination)
  property var chosenPlant: null
  property bool plantGateOpen: false
  property bool pickerOpen: false
  property bool finishConfirmOpen: finishConfirm.visible
  property bool pickerReasonShown: false
  property string errorText: ''
  signal plantSelected(var plant)
  signal divisionSelected(var division)
  signal formRequested(var plant, string outsideReason, string layerId)
  signal finishRequested(var division)
  signal returnedRecordSelected(var record)
  signal sentBackRefreshRequested()
  signal backRequested()
  signal retryPositioningRequested()
  signal directionsRequested()
  function dismissModalForBack() {
    if (picker.visible) { root.pickerOpen = false; return true; }
    if (sentBack.visible) { sentBack.visible = false; return true; }
    return false;
  }
  Component.onCompleted: {
    root.positionCollapsed = typeof settings !== 'undefined' && settings ? !!settings.value("agritwin/position_collapsed", true) : true;
    root.refreshPositionRows();
  }
  function refreshPositionRows() {
    var source = root.positionSource, info = source && source.positionInformation;
    function fmt(valid, value, digits, suffix) { return valid ? Number(value).toFixed(digits) + suffix : "-"; }
    var rows = [
      {label:"LAT / LON", value: info && info.latitudeValid && info.longitudeValid ? Number(info.latitude).toFixed(5) + ", " + Number(info.longitude).toFixed(5) : "-"},
      {label:"ACCURACY", value: info && info.haccValid ? "±" + fmt(true, info.hacc, 0, " m") : "-"},
      {label:"ALTITUDE", value: info ? fmt(info.altitudeValid, info.altitude, 0, " m") : "-"},
      {label:"SPEED", value: info ? fmt(info.speedValid, Number(info.speed) * 3.6, 1, " km/h") : "-"},
      {label:"HEADING", value: info ? fmt(info.directionValid, info.direction, 0, "°") : "-"},
      {label:"SATELLITES", value: info && info.satellitesInUseValid ? String(info.satellitesInUse) : "-"}
    ];
    root.positionRows = rows;
    root.accuracyText = info && info.haccValid ? "±" + String(Math.round(info.hacc)) + " m" : "-";
  }
  Timer { interval: 1000; repeat: true; running: root.visible; onTriggered: root.refreshPositionRows() }
  Column {
    id: mapTopControls
    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: root.safeTop + 16; spacing: 12
    Row { width: parent.width; spacing: 8
      Rectangle { visible: false; width: Math.max(0, parent.width - sync.width - 8); height: sync.height; radius: 24; color: graphite.night; border.color: graphite.nightLine
        Row { anchors.fill: parent; anchors.leftMargin: 14; spacing: 8
          Rectangle { width: 9; height: 9; radius: 5; color: root.ready ? graphite.leaf : root.statusText.indexOf('GPS') >= 0 ? graphite.coral : graphite.amber; anchors.verticalCenter: parent.verticalCenter }
          Text { text: root.statusText.toUpperCase(); color: graphite.nightInk; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.5; elide: Text.ElideRight; width: parent.width - 34; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { anchors.fill: parent; enabled: root.statusText === 'Allow location to continue'; onClicked: root.retryPositioningRequested() }
      }
      SyncChip { id: sync; graphite: root.graphite; waiting: root.queueLength; onClicked: root.syncRequested() }
    }
    Rectangle { visible: false; width: Math.min(parent.width - root.metrics.touch - root.metrics.cardGap, 290); implicitHeight: positionContent.implicitHeight + 22; radius: 18; color: "#e91b1f22"; border.color: "#514a43"; clip: true
      Column { id: positionContent; anchors.fill: parent; anchors.margins: 11; spacing: 8
        Row { width: parent.width
          Text { visible: !root.positionCollapsed; text: "POSITION"; color: graphite.nightInk; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1; anchors.verticalCenter: parent.verticalCenter }
          Text { visible: root.positionCollapsed; text: (root.positionRows.length ? root.positionRows[0].value : "-") + "   ·   " + root.accuracyText; color: graphite.nightInk; font.pixelSize: 11; font.bold: true; elide: Text.ElideRight; width: parent.width - 54; anchors.verticalCenter: parent.verticalCenter }
          Item { visible: !root.positionCollapsed; width: parent.width - 98; height: 1 }
          ToolButton { width: 44; height: 44; icon.source: root.positionCollapsed ? "icons/ic_chevron_down.svg" : "icons/ic_chevron_up.svg"; icon.color: graphite.nightInk; icon.width: 24; icon.height: 24; onClicked: { root.positionCollapsed = !root.positionCollapsed; settings.setValue("agritwin/position_collapsed", root.positionCollapsed); } }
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
  }
  Rectangle { id: bottomPanel; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mapNav.top; anchors.bottomMargin: 12; anchors.leftMargin: 20; anchors.rightMargin: 20; height: bottomCard.implicitHeight + 34; radius: 28; color: graphite.night2; border.color: graphite.nightLine
    Column { id: bottomCard; anchors.fill: parent; anchors.margins: 17; spacing: 8
      Text { text: root.guide.headline; color: graphite.nightInk; font.pixelSize: 22; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
      Text { visible: String(root.guide.line || '').length > 0; text: root.guide.line; color: graphite.nightMuted; font.pixelSize: 15; wrapMode: Text.Wrap; width: parent.width }
      Button { visible: String(root.guide.primary || '').length > 0; width: parent.width; height: 52; text: root.guide.primary
        background: Rectangle { radius: 26; color: graphite.leaf }
        contentItem: Text { text: parent.text; color: graphite.night; font.pixelSize: 15; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: {
          if (root.guide.primary === 'Directions') root.directionsRequested();
          else if (root.guide.primary.indexOf('tree') >= 0 || root.guide.primary === 'Choose a form') { root.plantPickerRequested(); if (root.guide.primary === 'Choose a form') root.pickerOpen = true; }
          else if (root.guide.primary === 'Save') root.formRequested(root.chosenPlant, '', root.formLayers.length ? root.formLayers[0].id : '');
          else if (root.guide.primary === 'Yes, finish') finishConfirm.open();
        }
      }
      Button { objectName: 'finishDivisionButton'; visible: String(root.guide.secondary || '').length > 0; text: root.guide.secondary; height: 44; flat: true; width: parent.width
        contentItem: Text { text: parent.text; color: graphite.leaf; font.pixelSize: 14; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: { if (text === "I'm done" || text === 'Keep working') finishConfirm.open(); else if (text === 'Change tree') { root.pickerOpen = true; } }
      }
      Text { visible: root.fieldMessage.length > 0; text: root.fieldMessage; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width; font.pixelSize: 11 }
    }
  }
  Rectangle { anchors.fill: parent; color: "#80000000"; visible: picker.visible; z: 20; MouseArea { anchors.fill: parent; onClicked: root.pickerOpen = false } }
  PlantPicker { id: picker; objectName: 'plantPicker'; z: 21; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Math.min(parent.height * 0.85, Math.max(350, 300 + root.plants.length * 82)); visible: root.pickerOpen; graphite: root.graphite; plants: root.plants; chosen: root.chosenPlant; gateOpen: root.plantGateOpen; currentFix: root.currentFix; formLayers: root.formLayers; safeTop: root.safeTop; reasonShown: root.pickerReasonShown
    onClosed: root.pickerOpen = false
    onPlantSelected: plant => root.plantSelected(plant)
    onRecordRequested: (plant, reason, layerId) => { root.formRequested(plant, reason, layerId); if (reason.length === 0) root.pickerOpen = false }
  }
  BottomNav { id: mapNav; z: 15; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: root.safeBottom + root.metrics.cardGap; width: parent.width; graphite: root.graphite; current: 'map'; onNavigate: destination => root.navigationRequested(destination) }
  SentBackScreen { id: sentBack; anchors.fill: parent; visible: false; graphite: root.graphite; records: root.returnedRecords; message: root.sentBackMessage; safeTop: root.safeTop; safeBottom: root.safeBottom
    onRecordSelected: record => { sentBack.visible = false; root.returnedRecordSelected(record); }
    onRefreshRequested: root.sentBackRefreshRequested()
  }
  Dialog {
    id: finishConfirm; width: Math.min(root.width - root.metrics.screenMargin * 2, 360); title: 'Finish division'; standardButtons: Dialog.Yes | Dialog.No
    contentItem: Text { text: 'Submit this division as complete?'; color: root.graphite.ink; padding: root.metrics.cardPadding; width: finishConfirm.width - root.metrics.cardPadding * 2; wrapMode: Text.Wrap }
    onAccepted: root.finishRequested(root.selected)
  }
}
