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
  property var guide: ({ state: 5, headline: 'Finding your location', line: 'Check that Location is on in your phone, then stand in the open', primary: '', secondary: '', canRecord: false })
  property string statusText: 'Waiting for GPS…'
  property var plants: []
  property var currentPlants: []
  property var mapPlants: []
  property var markerClusters: []
  property string markerClusterKey: ''
  property var clusterChoice: []
  property var formLayers: []
  readonly property bool formsShown: !root.guide.colleagueRecorded && (root.guide.state === 10 || root.guide.state === 13 || (root.guide.state === 12 && root.formListOpen))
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
  readonly property real mapViewportTop: Math.max(mapTopControls.y + mapTopControls.height, mapTools.y + mapTools.height, positionCard.visible ? positionCard.y + positionCard.height : 0) + 28
  readonly property real mapViewportBottom: Math.max(mapViewportTop, bottomPanel.y - 36)
  property var positionRows: []
  property string accuracyText: "-"
  property string guidanceDistance: ""
  property var clusterStatus: ({ zone:'unknown', title:'Finding your location', detail:'' })
  property real compassTarget: NaN
  property string divisionName: root.selected ? String(root.selected.properties.division_label || root.selected.properties.label || root.selected.properties.division_name || root.selected.properties.division_id || "Division") : ""
  property int doneCount: root.selected && root.selected.properties.done_count !== undefined ? Number(root.selected.properties.done_count) : 0
  property int totalCount: root.selected && root.selected.properties.plants ? root.selected.properties.plants.length : 0
  property int nearbyCount: root.plants.length
  readonly property real formListMaxHeight: Math.max(84, Math.min(204, Math.floor((root.height - 480) / 60) * 60 + 24))
  signal syncRequested()
  signal plantPickerRequested()
  signal actionRequested(string actionId, string layerId)
  signal markerTapped(var plant)
  signal navigationRequested(string destination)
  property var chosenPlant: null
  property bool plantGateOpen: false
  property bool pickerOpen: false
  property bool finishConfirmOpen: finishConfirm.visible
  property bool pickerReasonShown: false
  property bool formListOpen: false
  property bool workerOutsideViewport: false
  property string errorText: ''
  // Asking why a tree cannot be reached lasts only as long as that panel is open.
  onPickerOpenChanged: if (!pickerOpen) pickerReasonShown = false
  signal plantSelected(var plant)
  signal divisionSelected(var division)
  signal formRequested(var plant, string outsideReason, string layerId)
  signal finishRequested(var division)
  signal returnedRecordSelected(var record)
  signal sentBackRefreshRequested()
  signal backRequested()
  signal retryPositioningRequested()
  signal directionsRequested()
  signal nextTreeRequested()
  signal mapButtonPressed(string action)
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
  Timer {
    interval: 700
    repeat: true
    running: root.visible && (root.guide.state === 6 || root.guide.state === 9) && !!root.currentFix && !!root.mapSettings
    onTriggered: {
      var worker = guidanceCanvas.point(root.currentFix.lat, root.currentFix.lon);
      var outside = worker.x < 12 || worker.x > root.width - 12 || worker.y < root.mapViewportTop || worker.y > root.mapViewportBottom;
      if (outside && !root.workerOutsideViewport) root.actionRequested(root.guide.state === 6 ? 'showDivision' : 'showMe', '');
      root.workerOutsideViewport = outside;
    }
  }
  Canvas { id: guidanceCanvas; anchors.fill: parent; z: 1; renderTarget: Canvas.FramebufferObject
    function point(lat, lon) {
      if (!root.mapSettings) return Qt.point(-1000,-1000);
      var mapPoint = GeometryUtils.reprojectPoint(GeometryUtils.point(Number(lon),Number(lat)),CoordinateReferenceSystemUtils.wgs84Crs(),root.mapSettings.destinationCrs);
      return root.mapSettings.coordinateToScreen(mapPoint);
    }
    onPaint: {
      var c=getContext('2d'); c.reset(); c.clearRect(0,0,width,height); var ms=root.mapSettings; if(!ms) return;
      var feature=root.selected, props=feature && feature.properties || {}, geometry=feature && feature.geometry;
      function drawRing(ring) { if(!ring || !ring.length) return; c.beginPath(); ring.forEach(function(x,i){var q=point(x[1],x[0]); if(i)c.lineTo(q.x,q.y);else c.moveTo(q.x,q.y);}); c.closePath(); c.fillStyle='rgba(33,118,69,0.08)'; c.fill(); c.strokeStyle='#ffffff'; c.lineWidth=5; c.stroke(); c.strokeStyle='#237a48'; c.lineWidth=2.5; c.stroke(); }
      if(geometry && geometry.type==='Polygon') geometry.coordinates.forEach(drawRing);
      if(geometry && geometry.type==='MultiPolygon') geometry.coordinates.forEach(function(poly){poly.forEach(drawRing);});
      var labelPoint=null, labelText=String(root.guidanceDistance || ''), labelWidth=0;
      root.markerClusters.forEach(function(g){
        if(g.plants.length>1){c.beginPath();c.arc(g.x,g.y,13,0,Math.PI*2);c.fillStyle=g.plants.every(function(p){return p.done;})?'#267b43':'#173423';c.fill();c.strokeStyle='#ffffff';c.lineWidth=1.5;c.stroke();c.fillStyle='#ffffff';c.font='bold 12px sans-serif';c.textAlign='center';c.fillText(String(g.plants.length),g.x,g.y+4);}
        else {var p=g.plants[0];c.beginPath();c.arc(g.x,g.y,5,0,Math.PI*2);c.fillStyle=p.done?'#2d854e':'#ffffff';c.fill();c.strokeStyle='#173423';c.lineWidth=2;c.stroke();c.beginPath();c.arc(g.x,g.y,7,0,Math.PI*2);c.strokeStyle='#ffffff';c.lineWidth=2;c.stroke();}
      });
      var loc=root.currentFix, target=null;
      if(root.chosenPlant && root.guide.state!==14) target=point(root.chosenPlant.lat,root.chosenPlant.lon);
      else if(loc && geometry) { var edge=FieldLogic.distanceToDivision(feature,loc.lat,loc.lon); target=point(edge.lat,edge.lon); }
      if(loc) { var worker=point(loc.lat,loc.lon); var info=root.positionSource && root.positionSource.positionInformation, unitsPerPixel=Number(ms.mapUnitsPerPixel), crs=ms.destinationCrs, authid=crs && typeof crs.authid==='function' ? crs.authid() : crs && crs.authid ? crs.authid : crs, geographic=String(authid).indexOf('4326')>=0, acc=info && info.haccValid && unitsPerPixel>0 ? Number(info.hacc)/(unitsPerPixel*(geographic?111320:1)) : 0;
        if(acc>6){c.beginPath();c.arc(worker.x,worker.y,acc,0,Math.PI*2);c.fillStyle='rgba(35,105,170,0.10)';c.fill();}
        var insideTarget=root.chosenPlant && root.guide.state!==14 ? Number(root.chosenPlant.distance_m||0)<=Number(root.chosenPlant.radius_m||0) : !!(geometry && FieldLogic.distanceToDivision(feature,loc.lat,loc.lon).d<=0);
        if(target && target.x>-100 && labelText && Math.hypot(target.x-worker.x,target.y-worker.y)>=90 && !insideTarget) { c.beginPath(); c.setLineDash([7,6]); c.moveTo(worker.x,worker.y); c.lineTo(target.x,target.y); c.strokeStyle='#ffffff'; c.lineWidth=5; c.stroke(); c.strokeStyle='#1769aa'; c.lineWidth=2.5; c.stroke(); c.setLineDash([]); labelWidth=Math.min(230,c.measureText(labelText).width+20); var ratio=Math.min(0.82,Math.max(0.5,(32+labelWidth/2)/Math.max(1,Math.hypot(target.x-worker.x,target.y-worker.y)))); labelPoint=Qt.point(worker.x+(target.x-worker.x)*ratio,worker.y+(target.y-worker.y)*ratio); }
        c.beginPath(); c.arc(worker.x,worker.y,6,0,Math.PI*2); c.fillStyle='#1769aa'; c.fill(); c.strokeStyle='white'; c.lineWidth=2; c.stroke();
        if(labelPoint){c.beginPath();c.arc(labelPoint.x-labelWidth/2+13,labelPoint.y,13,Math.PI/2,Math.PI*1.5);c.arc(labelPoint.x+labelWidth/2-13,labelPoint.y,13,-Math.PI/2,Math.PI/2);c.closePath();c.fillStyle='#14221b';c.fill();c.fillStyle='white';c.font='bold 12px sans-serif';c.textAlign='center';c.fillText(labelText,labelPoint.x,labelPoint.y+4);}
      }
      if(root.chosenPlant){var selectedPoint=point(root.chosenPlant.lat,root.chosenPlant.lon);c.beginPath();c.arc(selectedPoint.x,selectedPoint.y,10,0,Math.PI*2);c.strokeStyle='#35a85a';c.lineWidth=2;c.stroke();}
    }
    Connections { target: root.mapSettings; ignoreUnknownSignals: true; function onExtentChanged(){if(root.visible){root.rebuildMarkerClusters();guidanceCanvas.requestPaint()}} }
    Connections { target: root; function onCurrentFixChanged(){if(root.visible)guidanceCanvas.requestPaint()} function onChosenPlantChanged(){if(root.visible)guidanceCanvas.requestPaint()} function onMapPlantsChanged(){if(root.visible)guidanceCanvas.requestPaint()} }
    TapHandler {
      onTapped: function(eventPoint) {
        var best = null, bestDistance = 22;
        for (var i = 0; i < root.markerClusters.length; i++) {
          var group = root.markerClusters[i], d = Math.hypot(group.x - eventPoint.position.x, group.y - eventPoint.position.y);
          if (d <= bestDistance) { best = group; bestDistance = d; }
        }
        if (!best) return;
        if (best.plants.length === 1) root.markerTapped(best.plants[0]);
        else { root.clusterChoice = best.plants; treeChooser.open(); }
      }
    }
  }
  function rebuildMarkerClusters() {
    var groups=[], plants=root.mapPlants||[];
    function point(lat,lon) { if(!root.mapSettings)return Qt.point(-1000,-1000); var p=GeometryUtils.reprojectPoint(GeometryUtils.point(Number(lon),Number(lat)),CoordinateReferenceSystemUtils.wgs84Crs(),root.mapSettings.destinationCrs); return root.mapSettings.coordinateToScreen(p); }
    plants.forEach(function(p){var q=point(p.lat,p.lon),g=null;if(root.chosenPlant&&String(root.chosenPlant.id)===String(p.id)){groups.push({x:q.x,y:q.y,plants:[p],selected:true});return;}for(var i=0;i<groups.length;i++)if(!groups[i].selected&&Math.hypot(groups[i].x-q.x,groups[i].y-q.y)<28){g=groups[i];break;}if(!g){g={x:q.x,y:q.y,plants:[]};groups.push(g);}var n=g.plants.length;g.x=(g.x*n+q.x)/(n+1);g.y=(g.y*n+q.y)/(n+1);g.plants.push(p);});
    root.markerClusters=groups;
  }
  onMapPlantsChanged: rebuildMarkerClusters()
  onMapSettingsChanged: rebuildMarkerClusters()
  Dialog {
    id: treeChooser; objectName: 'treeChooser'; modal: true; parent: Overlay.overlay; anchors.centerIn: parent; padding: 20; topPadding: 16
    width: Math.min(root.width - 40, 360)
    background: Rectangle { color: root.graphite.night2; radius: 28; border.color: root.graphite.nightLine }
    contentItem: Column {
      spacing: 12
      Column {
        width: parent.width; spacing: 2
        Text { text: 'Which tree?'; color: root.graphite.nightInk; font.pixelSize: 22; font.bold: true; width: parent.width; elide: Text.ElideRight }
        Text { text: root.clusterChoice.length + ' trees close together'; color: root.graphite.nightMuted; font.pixelSize: 13; width: parent.width; elide: Text.ElideRight }
      }
      ListView {
        width: parent.width; height: Math.min(contentHeight, Math.max(120, root.height * 0.5)); clip: true; spacing: 8; model: root.clusterChoice; boundsBehavior: Flickable.StopAtBounds
        delegate: Button {
          id: treeRow; required property var modelData
          width: ListView.view.width; height: 52; enabled: !modelData.done; padding: 0
          Accessible.name: String(modelData.id)
          onClicked: { treeChooser.close(); root.markerTapped(modelData); }
          background: Rectangle { radius: 18; color: treeRow.modelData.done ? root.graphite.night3 : treeRow.pressed ? root.graphite.night3 : root.graphite.night; border.color: root.graphite.nightLine }
          contentItem: Item {
            Text { anchors.left: parent.left; anchors.leftMargin: 18; anchors.verticalCenter: parent.verticalCenter; text: String(treeRow.modelData.id).replace(/^[^-]+-/, ''); color: root.graphite.nightInk; font.pixelSize: 15; font.bold: true }
            Text { anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter; visible: !!treeRow.modelData.done; text: 'Recorded'; color: root.graphite.nightMuted; font.pixelSize: 13 }
          }
        }
      }
      Button {
        width: parent.width; height: 44; padding: 0; onClicked: treeChooser.close()
        background: Item {}
        contentItem: Text { text: 'Cancel'; color: root.graphite.leaf; font.pixelSize: 15; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
      }
    }
  }
  Column {
    id: mapTopControls
    z: 2
    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.topMargin: root.safeTop + 16; spacing: 12
    // Position, division and unsent records share one row.
    Item {
      id: statusRow; width: parent.width; height: sync.height
      readonly property int pillHeight: 44
      readonly property bool narrow: width < 350 // accuracy is then shown only in the position card
      Item {
        id: positionTouchTarget
        readonly property var latLon: String(root.positionRows.length ? root.positionRows[0].value : '-').split(', ')
        width: root.selected ? latLonText.implicitWidth + (accuracy.visible ? accuracy.implicitWidth + 32 : 26) : statusRow.width - sync.width - 6; height: parent.height
        Rectangle {
          id: positionPill; objectName: 'positionPill'; anchors.verticalCenter: parent.verticalCenter
          width: parent.width; height: statusRow.pillHeight; radius: height / 2; color: graphite.night; border.color: root.positionCollapsed ? graphite.nightLine : graphite.leaf
          Text { id: latLonText; objectName: 'latLonText'; x: 13; anchors.verticalCenter: parent.verticalCenter; text: positionTouchTarget.latLon.join('\n'); color: graphite.nightInk; font.pixelSize: 11; font.bold: true }
          Text { id: accuracy; visible: !statusRow.narrow || !root.selected; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: root.accuracyText; color: graphite.nightMuted; font.pixelSize: 11 }
        }
        MouseArea { anchors.fill: parent; onClicked: { root.positionCollapsed = !root.positionCollapsed; settings.setValue('agritwin/position_collapsed', root.positionCollapsed); } }
      }
      Rectangle {
        id: clusterIndicator; objectName: 'clusterIndicator'; visible: !!root.selected
        // "Away from Cluster 2" where it fits, else "Cluster 2" over "Away · 171 m SW".
        readonly property var parts: String(root.clusterStatus.title).match(/^(Inside|Near|Away) (?:from )?(.+)$/)
        readonly property bool tight: !!parts && Math.max(fullTitle.width, fullDetail.width) > textArea.width
        readonly property string shortDetail: String(statusRow.width < 300 ? String(root.clusterStatus.detail).replace(/ [a-z-]+$/, '') : root.clusterStatus.detail).replace(/(north|south)(-?)/g, function (word) { return word.charAt(0).toUpperCase(); }).replace('east', 'E').replace('west', 'W')
        anchors.left: positionTouchTarget.right; anchors.leftMargin: 6; anchors.right: sync.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
        height: statusRow.pillHeight; radius: height / 2; color: graphite.night; border.color: graphite.nightLine
        TextMetrics { id: fullTitle; font: clusterTitle.font; text: root.clusterStatus.title }
        TextMetrics { id: fullDetail; font: clusterDetail.font; text: root.clusterStatus.detail }
        Rectangle { objectName: 'clusterDot'; x: 11; width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: ({ inside: graphite.leaf, near: graphite.amber, away: graphite.coral })[root.clusterStatus.zone] || graphite.nightMuted }
        Column {
          id: textArea; anchors.left: parent.left; anchors.leftMargin: 25; anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
          Text {
            id: clusterTitle; objectName: 'clusterTitle'; width: parent.width
            text: clusterIndicator.tight ? clusterIndicator.parts[2] : root.clusterStatus.title
            color: graphite.nightInk; font.pixelSize: statusRow.width < 300 ? 11 : 12; font.bold: true; elide: Text.ElideRight
            wrapMode: root.clusterStatus.zone === 'unknown' ? Text.WordWrap : Text.NoWrap; maximumLineCount: 2
          }
          Text {
            id: clusterDetail; objectName: 'clusterDetail'; width: parent.width; visible: text.length > 0
            text: clusterIndicator.tight ? clusterIndicator.parts[1] + (root.clusterStatus.detail ? ' · ' + clusterIndicator.shortDetail : '') : root.clusterStatus.detail
            color: graphite.nightMuted; font.pixelSize: 11; elide: Text.ElideRight
          }
        }
        MouseArea { anchors.fill: parent; onClicked: root.actionRequested('showDivision', '') }
      }
      SyncChip { id: sync; anchors.right: parent.right; pillHeight: statusRow.pillHeight; graphite: root.graphite; waiting: root.queueLength; onClicked: root.syncRequested() }
    }
  }
  Item {
    id: mapTools
    z: 3
    anchors.left: parent.left; anchors.right: parent.right
    anchors.top: mapTopControls.bottom; anchors.topMargin: 12
    anchors.leftMargin: 20; anchors.rightMargin: 20
    // The map is fitted below the compass. The stacked buttons only edge the map, so they do not count.
    height: compass.height * compass.scale
    readonly property bool shortLayout: y + mapButtons.stackedHeight + 4 > bottomPanel.y
    Compass {
      id: compass; objectName: 'compass'
      anchors.left: parent.left; anchors.top: parent.top
      graphite: root.graphite; positionSource: root.positionSource; targetBearing: root.compassTarget
      scale: Math.max(0.75, Math.min(1, (bottomPanel.y - mapTools.y - 4) / 88))
      transformOrigin: Item.TopLeft
      visible: root.positionCollapsed && bottomPanel.y - mapTools.y >= 66
      onClicked: if (root.mapSettings) root.mapSettings.rotation = 0
    }
    MapButtons {
      id: mapButtons
      anchors.right: parent.right; anchors.top: parent.top
      graphite: root.graphite; metrics: root.metrics
      horizontal: mapTools.shortLayout
      visible: !root.pickerOpen && (root.positionCollapsed || !mapTools.shortLayout)
      onPressed: action => root.mapButtonPressed(action)
    }
  }
  // Covers the compass while open, never the buttons.
  Rectangle {
    id: positionCard; objectName: 'positionCard'
    z: 4
    visible: !root.positionCollapsed
    x: 20; y: mapTopControls.y + mapTopControls.height + 12
    width: Math.min(root.width - root.metrics.touch - root.metrics.cardGap - 40, 290); implicitHeight: positionContent.implicitHeight + 22; radius: 18; color: "#e91b1f22"; border.color: "#514a43"; clip: true
    Column { id: positionContent; anchors.fill: parent; anchors.margins: 11; spacing: 8
      Row { width: parent.width
        Text { text: "POSITION"; color: graphite.nightInk; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1; anchors.verticalCenter: parent.verticalCenter }
        Item { width: parent.width - 98; height: 1 }
        ToolButton { width: 44; height: 44; icon.source: "icons/ic_chevron_up.svg"; icon.color: graphite.nightInk; icon.width: 24; icon.height: 24; onClicked: { root.positionCollapsed = true; settings.setValue("agritwin/position_collapsed", true); } }
      }
      Grid { columns: 2; columnSpacing: 16; rowSpacing: 6
        Repeater { model: root.positionRows
          delegate: Column { required property var modelData; width: (positionContent.width - 16) / 2; spacing: 1
            Text { text: modelData.label; color: graphite.nightMuted; font.pixelSize: 9 }
            Text { text: modelData.value; color: graphite.nightInk; font.pixelSize: 11; font.bold: true; elide: Text.ElideRight; width: parent.width }
          }
        }
      }
    }
  }
  Rectangle { id: bottomPanel; objectName: 'bottomPanel'; z: 2; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: mapNav.top; anchors.bottomMargin: 12; anchors.leftMargin: 20; anchors.rightMargin: 20; height: bottomCard.implicitHeight + 34; radius: 28; color: graphite.night2; border.color: graphite.nightLine
    Column { id: bottomCard; anchors.fill: parent; anchors.margins: 17; spacing: 8
      Text { text: root.guide.headline; color: graphite.nightInk; font.pixelSize: 22; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
      Text { visible: String(root.guide.line || '').length > 0; text: root.guide.line; color: graphite.nightMuted; font.pixelSize: 15; wrapMode: Text.Wrap; width: parent.width }
      Text { visible: !!root.guide.gpsWarning; text: 'GPS is ±' + Math.round(Number(root.guide.gpsAccuracy)) + ' m. Wait for a better position if you can.'; color: graphite.amber; font.pixelSize: 11; wrapMode: Text.Wrap; width: parent.width }
      Item { visible: String(root.guide.line || '').length > 0 && (String(root.guide.primary || '').length > 0 || String(root.guide.secondary || '').length > 0 || !!root.guide.tertiaryAction || root.guide.state === 10 || root.guide.state === 13); width: 1; height: 8 }
      Item { id: formListViewport; width: parent.width; height: fieldFormList.height; visible: root.formsShown
      ListView { id: fieldFormList; objectName: 'fieldFormList'; visible: root.formsShown; width: parent.width; height: Math.min(contentHeight, root.formListMaxHeight); clip: true; spacing: 8; model: root.formLayers
        delegate: Button { required property var modelData; objectName: 'fieldFormButton'; width: ListView.view.width; height: 52; text: modelData.name
          background: Rectangle { radius: 26; color: graphite.night; border.width: 1; border.color: graphite.nightLine }
          padding: 0
          topInset: 0
          bottomInset: 0
          contentItem: Item {
            Text { anchors.left: parent.left; anchors.right: formChevron.left; anchors.leftMargin: 20; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.name; color: graphite.nightInk; font.pixelSize: 15; font.bold: true; elide: Text.ElideRight }
            Image { id: formChevron; anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; source: 'icons/ic_chevron_right_white_24dp.svg'; sourceSize.width: 60; sourceSize.height: 60 }
          }
          onClicked: root.actionRequested('openForm:' + modelData.id, modelData.id)
        }
      }
      Rectangle { objectName: 'formListFade'; visible: fieldFormList.visible && fieldFormList.contentHeight > fieldFormList.height + 1; x: 0; y: fieldFormList.height - 24; width: fieldFormList.width; height: 24; z: 2; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(graphite.night2.r, graphite.night2.g, graphite.night2.b, 0) } GradientStop { position: 1; color: graphite.night2 } } }
      }
      Button { objectName: 'primaryGuideButton'; visible: String(root.guide.primary || '').length > 0; width: parent.width; height: 52; text: root.guide.primary; id: primaryGuideButton
        enabled: root.guide.primaryAction !== 'done' && !root.guide.finishing || (!root.guide.finishing && !root.guide.finishBlocked)
        background: Rectangle { radius: 26; color: primaryGuideButton.down ? Qt.darker(graphite.leaf, 1.2) : graphite.leaf }
        contentItem: Text { text: parent.text; color: graphite.night; font.pixelSize: 15; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: root.actionRequested(String(root.guide.primaryAction || ''), '')
      }
      Row { visible: String(root.guide.secondary || '').length > 0 || !!root.guide.tertiaryAction; width: parent.width; spacing: 8
      Button { objectName: 'finishDivisionButton'; enabled: root.guide.secondaryAction !== 'done' || !root.guide.finishBlocked; opacity: enabled ? 1 : 0.45; visible: String(root.guide.secondary || '').length > 0; text: root.guide.secondary; height: 44; flat: true; width: root.guide.tertiaryAction ? (parent.width - 8) / 2 : parent.width
        contentItem: Text { text: parent.text; color: graphite.leaf; font.pixelSize: 14; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: root.actionRequested(String(root.guide.secondaryAction || ''), '')
      }

      Button { visible: !!root.guide.tertiaryAction; width: (parent.width - 8) / 2; height: 44; flat: true; text: root.guide.tertiary || ''
        contentItem: Text { text: parent.text; color: graphite.leaf; font.pixelSize: 14; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: root.actionRequested(String(root.guide.tertiaryAction || ''), '')
      }
      }
      Text { objectName: 'fieldMessageText'; visible: root.fieldMessage.length > 0 && (root.guide.state !== 12 || root.fieldMessage.indexOf('Not sent') === 0); text: root.fieldMessage; color: graphite.nightMuted; wrapMode: Text.Wrap; width: parent.width; font.pixelSize: 11 }
    }
  }
  Rectangle { anchors.fill: parent; color: "#80000000"; visible: picker.visible; z: 20; MouseArea { anchors.fill: parent; onClicked: root.pickerOpen = false } }
  PlantPicker { id: picker; objectName: 'plantPicker'; z: 21; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 20; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: root.safeBottom + 20; height: Math.min(parent.height * 0.8, picker.desiredHeight); visible: root.pickerOpen; graphite: root.graphite; plants: root.plants; allPlants: root.currentPlants; chosen: root.chosenPlant; gateOpen: root.plantGateOpen; currentFix: root.currentFix; formLayers: root.formLayers; safeTop: root.safeTop; safeBottom: root.safeBottom; reasonShown: root.pickerReasonShown
    onClosed: root.pickerOpen = false
    onPlantSelected: plant => { root.plantSelected(plant); root.pickerOpen = false; }
    onRecordRequested: (plant, reason, layerId) => { root.formRequested(plant, reason, layerId); root.pickerOpen = false }
  }
  BottomNav { id: mapNav; z: 15; visible: root.guide.state !== 11; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: root.safeBottom + root.metrics.cardGap; width: parent.width; graphite: root.graphite; current: 'map'; onNavigate: destination => root.navigationRequested(destination) }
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
