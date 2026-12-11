import QtQuick
import QtQuick.Controls
import org.qfield
import "logic.js" as Logic
import "api.js" as Api
import "field_logic.js" as FieldLogic

Item {
  id: plugin
  objectName: 'agritwinHomePlugin'
  // QField creates plugins without a visual parent: attach to the main window so the screens are drawn.
  parent: iface.mainWindow().contentItem
  anchors.fill: parent
  z: 9000
  property var graphite: Graphite {}
  property var cloudConnection: iface.findItemByObjectName('cloudConnection')
  property var cloudProjectsModel: iface.findItemByObjectName('cloudProjectsModel')
  property var config: ({})
  property string screen: 'signin'
  property var todayData: ({})
  property var divisions: []
  property var downloadIds: []
  property int downloadIndex: 0
  property string token: ''
  property string username: ''
  property string home: 'today'
  property string updatedAt: ''
  property bool signOutAfterSync: false
  property string apiRoot: ''
  property string fieldProjectId: ''
  property var fieldConfig: ({ readiness_rules: { near_meters: 50, leave_meters: 150, max_accuracy_meters: 25 } })
  property var fieldScope: null
  property bool fieldScopeFresh: false
  property double fieldScopeCheckedAt: 0
  property bool fieldReady: false
  property string fieldStatus: 'Waiting for GPS…'
  property var activeDivision: null
  property var nearbyPlants: []
  property var chosenPlant: null
  property var currentFix: null
  property var fieldQueue: []
  property bool fieldSending: false
  property var donePlants: ({})
  property string lastFixKey: ''
  property var returnedRecords: []
  property string outsideReason: ''
  property string fieldMessage: ''
  property string choiceLayerId: ''
  property string permitsLayerId: ''
  property string permitsFor: ''
  property var positionSource: iface.findItemByObjectName('positionSource')
  Timer { interval: 2000; repeat: true; running: plugin.screen === 'field'; onTriggered: { plugin.evaluateFieldState(); plugin.updateFieldLayers(); } }
  Timer { interval: 3000; repeat: true; running: plugin.screen === 'field'; onTriggered: plugin.captureCurrentPosition() }
  Timer { interval: 10000; repeat: true; running: plugin.screen === 'field'; onTriggered: { plugin.persistQueue(); plugin.uploadPositions(); if (plugin.fieldReady) plugin.fetchMyPath(); if (Date.now() - plugin.fieldScopeCheckedAt > 120000) plugin.loadFieldScope(); } }

  Component.onCompleted: {
    iface.findItemByObjectName('welcomeScreen').visible = false;
    try {
      var request = new XMLHttpRequest();
      request.open('GET', Qt.resolvedUrl('config.json'), false);
      request.send();
      config = JSON.parse(request.responseText);
    } catch (e) {
      config = { agritwinUrl: 'https://agritwin.manchitraprajna.com', qfieldcloudUrl: 'https://qfield.manchitraprajna.com' };
    }
    token = String(settings.value('agritwin/token', '') || '');
    username = String(settings.value('agritwin/user', '') || '');
    home = String(settings.value('agritwin/home', '') || '');
    try { fieldConfig = JSON.parse(String(settings.value('agritwin/field_config', '{}') || '{}')); } catch (e) {}
    if (token) {
      apiRoot = config.agritwinUrl + '/api/method/agritwin_fieldops.integrations.mobile_live.';
      screen = home || 'today';
      if (screen === 'today') loadToday(false);
      loadFieldConfig();
    }
    iface.addItemToPluginsToolbar(todayButton);
  }

  function signIn(user, password) {
    signInScreen.busy = true;
    var url = config.agritwinUrl + '/api/method/agritwin_fieldops.mobile.sign_in';
    Api.post(url, { username: user, password: password }, '', function (status, payload) {
      signInScreen.busy = false;
      var data = payload && payload.message ? payload.message : payload;
      if (status !== 200 || !data || !(data.token || data.api_key || data.key)) {
        var message = payload && payload._server_messages;
        signInScreen.errorText = Logic.signInError(status, message || (payload && payload.message) || '');
        return;
      }
      token = data.token || data.api_key || data.key;
      username = data.qfield_username || data.username || user;
      home = Logic.homeFor(data);
      settings.setValue('agritwin/token', token);
      settings.setValue('agritwin/user', username);
      settings.setValue('agritwin/home', home);
      apiRoot = config.agritwinUrl + '/api/method/agritwin_fieldops.integrations.mobile_live.';
      loadFieldConfig();
      if (data.qfield_username && cloudConnection) {
        cloudConnection.url = config.qfieldcloudUrl;
        cloudConnection.username = data.qfield_username;
        cloudConnection.login(password);
      }
      screen = home;
      if (home === 'today') loadToday(true);
    });
  }

  function loadToday(showError) {
    Api.get(config.agritwinUrl + '/api/method/agritwin_fieldops.mobile.today', token, function (status, payload) {
      if (status === 200 && payload) {
        todayData = payload.message || payload;
        divisions = Logic.divisionsView(todayData, new Date().toISOString());
        updatedAt = new Date().toISOString();
        settings.setValue('agritwin/today', JSON.stringify(todayData));
        settings.setValue('agritwin/today_updated_at', updatedAt);
        beginDownloads();
      } else {
        try {
          updatedAt = String(settings.value('agritwin/today_updated_at', '') || '');
          todayData = JSON.parse(String(settings.value('agritwin/today', '{}')));
          divisions = Logic.divisionsView(todayData, new Date().toISOString());
          todayScreen.lastUpdated = updatedAt ? new Date(updatedAt).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : '';
        } catch (e) { divisions = []; }
        if (showError && !updatedAt) signInScreen.errorText = 'No connection. Check your signal and try again.';
      }
    });
  }

  function beginDownloads() {
    var localIds = [];
    var projectList = todayData.projects || [];
    for (var i = 0; i < projectList.length; i++) {
      var projectId = typeof projectList[i] === 'string' ? projectList[i] : (projectList[i].id || projectList[i].project_id);
      var project = cloudProjectsModel && projectId ? cloudProjectsModel.findProject(projectId) : null;
      if (project && project.localPath) localIds.push(projectId);
    }
    downloadIds = Logic.projectsToDownload(todayData, localIds);
    downloadIndex = 0;
    downloadNext();
  }

  function downloadNext() {
    if (!cloudProjectsModel || downloadIndex >= downloadIds.length) return;
    var id = downloadIds[downloadIndex++];
    cloudProjectsModel.appendProject(id);
  }

  function updateDownloadProgress() {
    if (!cloudProjectsModel) return;
    var progress = {};
    for (var i = 0; i < divisions.length; i++) {
      var projectId = String(divisions[i].project || '');
      var project = projectId ? cloudProjectsModel.findProject(projectId) : null;
      if (project && project.status === QfCloudProject.ProjectStatus.Downloading) progress[projectId] = project.downloadProgress;
    }
    todayScreen.progressByProject = progress;
  }

  function openDivision(division) {
    var id = String(division.project || '');
    if (!cloudProjectsModel || !id) return;
    var project = cloudProjectsModel.findProject(id);
    if (project && project.localPath) {
      iface.loadFile(project.localPath, project.name);
      fieldProjectId = id;
      try { fieldQueue = JSON.parse(String(settings.value(fieldQueueKey(id), '[]') || '[]')); } catch (e) { fieldQueue = []; }
      lastFixKey = String(settings.value(fieldCursorKey(id), '') || '');
      activeDivision = null;
      fieldScopeFresh = false;
      try { fieldScope = JSON.parse(String(settings.value('agritwin/field_scope/' + id, 'null') || 'null')); } catch (e) { fieldScope = null; }
      if (fieldScope && fieldScope.divisions && fieldScope.divisions.length) activeDivision = fieldScope.divisions[0];
      screen = 'field';
      loadFieldScope();
    }
  }

  function mobileLive(name) { return apiRoot + name; }
  function fieldQueueKey(projectId) { return 'agritwin/field_queue/' + projectId + '/' + encodeURIComponent(username); }
  function fieldCursorKey(projectId) { return 'agritwin/field_fix_cursor/' + projectId + '/' + encodeURIComponent(username); }
  function messageOf(payload) { return payload && payload.message !== undefined ? payload.message : payload; }
  function loadFieldConfig() {
    if (!apiRoot || !token) return;
    Api.postJson(mobileLive('app_config'), {}, token, function (status, payload) {
      if (status === 200) { fieldConfig = messageOf(payload) || fieldConfig; settings.setValue('agritwin/field_config', JSON.stringify(fieldConfig)); }
    });
  }
  function loadFieldScope() {
    if (!fieldProjectId || !token) return;
    fieldScopeCheckedAt = Date.now();
    Api.postJson(mobileLive('app_scope'), { project_id: fieldProjectId }, token, function (status, payload) {
      if (status !== 200) { fieldMessage = 'Work details need a connection. Cached work is view-only.'; fieldScopeFresh = false; return; }
      fieldScope = messageOf(payload) || null;
      var cloudUser = cloudConnection ? String(cloudConnection.username || username || '') : String(username || '');
      if (!fieldScope || !cloudUser || fieldScope.username !== cloudUser) {
        fieldMessage = 'Sign in to the matching field account to unlock assigned forms.';
        fieldScope = null; fieldScopeFresh = false;
        return;
      }
      fieldScopeFresh = true;
      settings.setValue('agritwin/field_scope/' + fieldProjectId, JSON.stringify(fieldScope));
      if (fieldScope && fieldScope.divisions) activeDivision = fieldScope.divisions[0] || null;
      var visitKey = String(fieldScope && fieldScope.tracks_since || '');
      var doneKey = 'agritwin/plants_done/' + fieldProjectId;
      if (String(settings.value(doneKey + '/visit', '') || '') !== visitKey) {
        donePlants = ({}); settings.setValue(doneKey, '{}'); settings.setValue(doneKey + '/visit', visitKey);
      } else {
        try { donePlants = JSON.parse(String(settings.value(doneKey, '{}') || '{}')); } catch (e) { donePlants = ({}); }
      }
      divisionScreen.plantGateOpen = !!(activeDivision && !(activeDivision.properties.plants || []).length);
      updateFieldLayers();
      loadSentBack();
    });
  }
  function divisionCenter(feature) {
    var points = [];
    function walk(value) {
      if (!Array.isArray(value)) return;
      if (value.length >= 2 && typeof value[0] === 'number' && typeof value[1] === 'number') points.push(value);
      else value.forEach(walk);
    }
    if (feature && feature.geometry) walk(feature.geometry.coordinates);
    if (!points.length) return null;
    var lat = 0, lon = 0;
    points.forEach(function (p) { lon += p[0]; lat += p[1]; });
    return { lat: lat / points.length, lon: lon / points.length };
  }
  function distanceMeters(a, b) {
    if (!a || !b) return -1;
    var kx = 111320 * Math.cos(a.lat * Math.PI / 180), ky = 110540;
    var dx = (b.lon - a.lon) * kx, dy = (b.lat - a.lat) * ky;
    return Math.sqrt(dx * dx + dy * dy);
  }
  function divisionIdsAtPosition(divisions, point) {
    if (!point) return [];
    var ids = [];
    function inRing(ring) {
      var inside = false;
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        var a = ring[i], b = ring[j];
        if (((a[1] > point.lat) !== (b[1] > point.lat)) && point.lon < (b[0] - a[0]) * (point.lat - a[1]) / (b[1] - a[1]) + a[0]) inside = !inside;
      }
      return inside;
    }
    function geometryContains(geometry) {
      if (!geometry) return false;
      var coordinates = geometry.coordinates || [];
      if (geometry.type === 'Polygon') return coordinates.length > 0 && inRing(coordinates[0]) && !coordinates.slice(1).some(inRing);
      if (geometry.type === 'MultiPolygon') return coordinates.some(function (polygon) { return polygon.length > 0 && inRing(polygon[0]) && !polygon.slice(1).some(inRing); });
      return false;
    }
    (divisions || []).forEach(function (division) {
      if (geometryContains(division.geometry)) ids.push((division.properties || {}).division_id);
    });
    return ids;
  }
  function evaluateFieldState() {
    if (!fieldScopeFresh) { fieldReady = false; fieldStatus = fieldScope ? 'Cached work · recording locked until checked online' : 'Work details need a connection'; return; }
    if (!fieldScope || !positionSource || !positionSource.positionInformation) { fieldReady = false; fieldStatus = 'Work details need a connection'; return; }
    if (!(fieldScope.divisions || []).length) { fieldReady = false; activeDivision = null; fieldStatus = 'No open division is assigned'; return; }
    var info = positionSource.positionInformation;
    var valid = info.latitudeValid && info.longitudeValid;
    var loc = valid ? { lat: info.latitude, lon: info.longitude } : null;
    currentFix = loc;
    var best = null, nearestDistance = -1;
    (fieldScope.divisions || []).forEach(function (d) {
      var center = divisionCenter(d), distance = distanceMeters(loc, center);
      if (distance >= 0 && (nearestDistance < 0 || distance < nearestDistance)) { best = d; nearestDistance = distance; }
    });
    if (best && activeDivision && best.properties.division_id !== activeDivision.properties.division_id) {
      if (!isFeatureFormOpen()) {
        chosenPlant = null; outsideReason = '';
        divisionScreen.plantGateOpen = !(best.properties.plants || []).length;
      }
    }
    if (best) activeDivision = best;
    var state = FieldLogic.evaluateReadiness({ ready: fieldReady }, { valid: valid, accuracy: info.haccValid ? info.hacc : NaN }, nearestDistance, fieldScope);
    fieldReady = state.ready;
    fieldStatus = state.reasonCode === 'ready' ? 'Ready · recording enabled' : state.reasonCode === 'gps_lost' ? 'GPS signal lost · open form stays available' : state.reasonCode === 'gps_improve' ? 'Improve GPS accuracy' : state.reasonCode === 'left' ? 'Walk back to your division' : 'Walk to your assigned division';
    if (valid && activeDivision) {
      var plants = activeDivision.properties.plants || [];
      nearbyPlants = FieldLogic.nearestPlants(plants.map(function (p) { return { id: p.id, lat: p.lat, lon: p.lon, r: p.r, done: !!p.done || !!donePlants[p.id] }; }), info.latitude, info.longitude, 4);
      if (chosenPlant) {
        var selected = plants.filter(function (p) { return p.id === chosenPlant.id; })[0];
        if (selected) {
          chosenPlant = FieldLogic.nearestPlants([selected], info.latitude, info.longitude, 1)[0];
          var gate = FieldLogic.plantGate({ open: divisionScreen.plantGateOpen, outsideReason: outsideReason }, chosenPlant.distance_m, chosenPlant.radius_m, isFeatureFormOpen());
          divisionScreen.plantGateOpen = gate.open || !!outsideReason || isFeatureFormOpen();
        }
      }
      if (!chosenPlant && !(activeDivision.properties.plants || []).length) divisionScreen.plantGateOpen = true;
    }
  }
  function choosePlant(plant) {
    chosenPlant = plant;
    outsideReason = '';
    divisionScreen.plantGateOpen = FieldLogic.plantGate({ open: false }, plant.distance_m, plant.radius_m, isFeatureFormOpen()).open;
    showChosenPlant();
  }
  function isFeatureFormOpen() {
    var drawer = iface.findItemByObjectName('overlayFeatureFormDrawer');
    return !!drawer && !!drawer.opened;
  }
  function requestPlantForm(plant, reason, layerId) {
    if (!activeDivision || !fieldReady) return;
    var plantMode = (activeDivision.properties.plants || []).length > 0;
    if (plantMode && !plant) return;
    if (reason) {
      if (!FieldLogic.outsideReasonAllowed(reason)) return;
      outsideReason = String(reason).trim(); showChosenPlant(); divisionScreen.plantGateOpen = true; return;
    }
    if (plantMode && !FieldLogic.plantGate({ open: divisionScreen.plantGateOpen, outsideReason: outsideReason }, plant.distance_m, plant.radius_m, isFeatureFormOpen()).allowed) return;
    var layers = activeDivision.properties.form_layers || [];
    var layer = layerId && layers.indexOf(layerId) >= 0 ? qgisProject.mapLayer(layerId) : null;
    if (!layer || layer.readOnly) { fieldMessage = 'Assigned form is unavailable or locked.'; return; }
    projectInfo.activeLayer = layer;
    var dashboard = iface.findItemByObjectName('dashBoard');
    if (dashboard) dashboard.activeLayer = layer;
    if (plant && iface.mapCanvas() && iface.mapCanvas().mapSettings) iface.mapCanvas().mapSettings.setCenter(GeometryUtils.reprojectPoint(GeometryUtils.point(plant.lon, plant.lat), CoordinateReferenceSystemUtils.wgs84Crs(), iface.mapCanvas().mapSettings.destinationCrs), true);
    var mainWindow = iface.mainWindow();
    if (mainWindow) mainWindow.changeMode('digitize');
    fieldMessage = outsideReason ? 'Record anyway reason saved for this form.' : 'Form ready. Use the add button to create the record.';
  }
  function showChosenPlant() {
    if (!qgisProject || !chosenPlant) return;
    try {
      if (choiceLayerId) ProjectUtils.removeMapLayer(qgisProject, choiceLayerId);
      var layer = LayerUtils.memoryLayerFromJsonString('Chosen plant', JSON.stringify({ type: 'FeatureCollection', features: [{ type: 'Feature', geometry: { type: 'Point', coordinates: [chosenPlant.lon, chosenPlant.lat] }, properties: { plant_id: chosenPlant.id, outside_reason: outsideReason } }] }), CoordinateReferenceSystemUtils.wgs84Crs());
      if (layer) { layer.readOnly = true; ProjectUtils.addMapLayer(qgisProject, layer); choiceLayerId = layer.id; }
    } catch (e) { fieldMessage = 'Could not prepare the selected plant for the form.'; }
  }
  function captureCurrentPosition() {
    if (!fieldReady || !positionSource || !positionSource.active) return;
    var info = positionSource.positionInformation;
    if (!info || !info.latitudeValid || !info.longitudeValid) return;
    var key = info.latitude.toFixed(7) + ',' + info.longitude.toFixed(7) + ',' + (info.utcDateTime ? String(info.utcDateTime) : '');
    if (key === lastFixKey) return;
    lastFixKey = key;
    var result = FieldLogic.queueAfterCapture(fieldQueue, { valid: true, key: key, lat: info.latitude, lon: info.longitude, accuracy: info.haccValid ? info.hacc : null, speed: info.speedValid ? info.speed : null, t: Date.now() }, '', 20000);
    fieldQueue = result.queue;
  }
  function updateFieldLayers() {
    if (!fieldScope) return;
    var permits = fieldScope.edit_permits || { allow: [], lock: [] };
    var permitKey = JSON.stringify(permits);
    if (permitKey !== permitsFor || !permitsLayerId) {
      permitsFor = permitKey;
      try {
        if (permitsLayerId) ProjectUtils.removeMapLayer(qgisProject, permitsLayerId);
        var features = [];
        (permits.allow || []).forEach(function (t) { features.push({ type: 'Feature', geometry: { type: 'Point', coordinates: [0, 0] }, properties: { t: t, kind: 'allow' } }); });
        (permits.lock || []).forEach(function (t) { features.push({ type: 'Feature', geometry: { type: 'Point', coordinates: [0, 0] }, properties: { t: t, kind: 'lock' } }); });
        features.push({ type: 'Feature', geometry: { type: 'Point', coordinates: [0, 0] }, properties: { t: '', kind: 'none' } });
        var permitsLayer = LayerUtils.memoryLayerFromJsonString('Edit permits', JSON.stringify({ type: 'FeatureCollection', features: features }), CoordinateReferenceSystemUtils.wgs84Crs());
        if (permitsLayer) { permitsLayer.readOnly = true; permitsLayer.flags = permitsLayer.flags | 8; ProjectUtils.addMapLayer(qgisProject, permitsLayer); permitsLayerId = permitsLayer.id; }
      } catch (e) { fieldMessage = 'Record edit permissions could not be refreshed.'; }
    }
    var activeIds = divisionIdsAtPosition(fieldScope.divisions || [], currentFix);
    if (!activeIds.length && activeDivision) activeIds = [activeDivision.properties.division_id];
    var scoped = FieldLogic.formScope(fieldScope, activeIds, fieldReady && fieldScopeFresh, divisionScreen.plantGateOpen, fieldScope.username);
    scoped.forEach(function (rule) {
      var layer = qgisProject.mapLayer(rule.layer_id);
      if (!layer) return;
      try { layer.subsetString = rule.filter; layer.readOnly = !rule.editable; } catch (e) {}
      try { layer.flags = rule.visible ? layer.flags & ~8 : layer.flags | 8; } catch (e) {}
    });
  }
  function finishDivision(division) {
    if (!division || !fieldProjectId) return;
    var props = division.properties || {};
    Api.postJson(mobileLive('app_finish_division'), { project_id: fieldProjectId, division_id: props.division_id }, token, function (status, payload) {
      if (status === 200) { fieldMessage = 'Division submitted. Thank you for completing this work.'; loadFieldScope(); }
      else fieldMessage = 'Could not finish this division. Check your connection and try again.';
    });
  }
  function loadSentBack() {
    if (!fieldProjectId) return;
    Api.postJson(mobileLive('app_sent_back'), { project_id: fieldProjectId }, token, function (status, payload) {
      if (status === 200) { returnedRecords = (messageOf(payload) || {}).records || []; divisionScreen.sentBackMessage = ''; }
      else divisionScreen.sentBackMessage = 'Sent-back records need a connection to refresh.';
    });
  }
  function formChoices() {
    if (!activeDivision || !qgisProject) return [];
    return (activeDivision.properties.form_layers || []).map(function (id) {
      var layer = qgisProject.mapLayer(id);
      return layer ? { id: id, name: String(layer.name).replace(/_/g, ' ') } : null;
    }).filter(function (row) { return !!row; });
  }
  function openReturnedRecord(record) {
    if (!record || !fieldScope || !qgisProject) return;
    var matchedDivision = (fieldScope.divisions || []).filter(function (division) { return division.properties.division_id === record.division_id; })[0];
    if (matchedDivision) activeDivision = matchedDivision;
    if (!activeDivision) return;
    var ids = activeDivision.properties.form_layers || [];
    var layer = null;
    for (var i = 0; i < ids.length; i++) {
      var candidate = qgisProject.mapLayer(ids[i]);
      if (candidate && (ids[i] === record.form || candidate.name === record.form)) { layer = candidate; break; }
    }
    if (!layer) { fieldMessage = 'The assigned form for this returned record is not in the downloaded project.'; return; }
    var recordId = record.record_id !== undefined ? record.record_id : record.id;
    if (recordId === undefined || recordId === null || !layer) {
      fieldMessage = 'The returned record identifier is unavailable in its assigned layer.'; return;
    }
    var iterator = LayerUtils.createFeatureIteratorFromExpression(layer, '"record_id" = ' + FieldLogic.sqlText(recordId));
    var feature = iterator && iterator.hasNext() ? iterator.next() : null;
    if (iterator) iterator.close();
    if (!feature || feature.id === undefined) { fieldMessage = 'The existing returned feature could not be found in its assigned layer.'; return; }
    projectInfo.activeLayer = layer;
    var dashboard = iface.findItemByObjectName('dashBoard');
    if (dashboard) dashboard.activeLayer = layer;
    var featureList = iface.findItemByObjectName('featureForm');
    var mainWindow = iface.mainWindow();
    if (mainWindow) mainWindow.changeMode('digitize');
    if (featureList && featureList.model && featureList.selection) {
      featureList.model.setFeatures(layer, '@id = ' + feature.id);
      featureList.selection.focusedItem = 0;
      featureList.state = 'FeatureFormEdit';
      fieldMessage = 'Returned record opened for correction.';
    } else {
      layer.subsetString = '"record_id" = ' + FieldLogic.sqlText(recordId);
      fieldMessage = 'Returned record filtered in its layer feature list; select it to edit.';
    }
    if (record.plant_id && currentFix && activeDivision) {
      var target = (activeDivision.properties.plants || []).filter(function (plant) { return plant.id === record.plant_id; })[0];
      if (target) choosePlant(FieldLogic.nearestPlants([target], currentFix.lat, currentFix.lon, 1)[0]);
    }
  }
  function onFieldFormSaved() {
    if (chosenPlant) {
      donePlants[chosenPlant.id] = true;
      settings.setValue('agritwin/plants_done/' + fieldProjectId, JSON.stringify(donePlants));
      fieldMessage = 'Saved – next plant';
      if (currentFix && activeDivision) {
        var next = FieldLogic.nextPlant(activeDivision.properties.plants || [], chosenPlant.id, donePlants, currentFix.lat, currentFix.lon);
        chosenPlant = next ? FieldLogic.nearestPlants([next], currentFix.lat, currentFix.lon, 1)[0] : null;
        outsideReason = '';
        divisionScreen.plantGateOpen = !!(chosenPlant && chosenPlant.distance_m <= chosenPlant.radius_m);
        if (chosenPlant) showChosenPlant();
      }
    }
    loadSentBack();
  }
  function persistQueue() {
    if (!fieldProjectId) return;
    settings.setValue(fieldQueueKey(fieldProjectId), JSON.stringify(fieldQueue));
    settings.setValue(fieldCursorKey(fieldProjectId), lastFixKey);
  }
  function uploadPositions() {
    if (!fieldProjectId || !fieldQueue.length || fieldSending) return;
    var batch = fieldQueue.slice(0, 500);
    fieldSending = true;
    Api.postJson(mobileLive('app_ingest'), { project_id: fieldProjectId, points: batch }, token, function (status, payload) {
      fieldSending = false;
      fieldQueue = FieldLogic.flushBatch(fieldQueue, status === 200);
      persistQueue();
    });
  }
  function fetchMyPath() {
    if (!fieldProjectId) return;
    Api.postJson(mobileLive('app_my_path'), { project_id: fieldProjectId }, token, function (status, payload) {
      if (status === 200) { divisionScreen.cleanedPath = (messageOf(payload) || {}).segments || []; divisionScreen.pathUntil = (messageOf(payload) || {}).until_ms || 0; }
    });
  }

  function signOut() {
    var pending = cloudProjectsModel && cloudProjectsModel.layerObserver && cloudProjectsModel.layerObserver.deltaFileWrapper ? cloudProjectsModel.layerObserver.deltaFileWrapper.count : 0;
    pending = Number(pending || 0) + fieldQueue.length;
    if (pending > 0) {
      pendingDialog.message = 'You have ' + pending + ' unsent records or position points. Sync first?';
      pendingDialog.open();
      return;
    }
    finishSignOut();
  }

  function finishSignOut() {
    settings.remove('agritwin/token');
    settings.remove('agritwin/user');
    settings.remove('agritwin/home');
    settings.remove('agritwin/today');
    settings.remove('agritwin/today_updated_at');
    token = ''; username = ''; todayData = ({}); divisions = []; screen = 'signin';
    if (cloudConnection) cloudConnection.logout();
  }

  Rectangle { anchors.fill: parent; color: graphite.night; visible: plugin.screen !== 'field' }
  SignInScreen {
    id: signInScreen; anchors.fill: parent; visible: plugin.screen === 'signin'; graphite: plugin.graphite
    onSignInRequested: (user, pass) => plugin.signIn(user, pass)
  }
  TodayScreen {
    id: todayScreen; anchors.fill: parent; visible: plugin.screen === 'today' || plugin.screen === 'farm'; graphite: plugin.graphite; divisions: plugin.divisions
    onRefreshRequested: plugin.loadToday(false)
    onDivisionSelected: division => plugin.openDivision(division)
    onSignOutRequested: plugin.signOut()
  }
  DivisionMapScreen {
    id: divisionScreen; anchors.fill: parent; visible: plugin.screen === 'field'; graphite: plugin.graphite
    divisions: plugin.fieldScope ? plugin.fieldScope.divisions || [] : []; selected: plugin.activeDivision
    ready: plugin.fieldReady; statusText: plugin.fieldStatus; plants: plugin.nearbyPlants; chosenPlant: plugin.chosenPlant
    formLayers: plugin.formChoices(); returnedRecords: plugin.returnedRecords; fieldMessage: plugin.fieldMessage
    positionPoints: plugin.fieldQueue; mapSettings: iface.mapCanvas() ? iface.mapCanvas().mapSettings : null; currentFix: plugin.currentFix
    onPlantSelected: plant => plugin.choosePlant(plant)
    onFormRequested: (plant, reason, layerId) => plugin.requestPlantForm(plant, reason, layerId)
    onDivisionSelected: division => { plugin.activeDivision = division; plugin.chosenPlant = null; plugin.outsideReason = ''; plugin.divisionScreen.plantGateOpen = !(division.properties.plants || []).length; plugin.updateFieldLayers(); }
    onFinishRequested: division => plugin.finishDivision(division)
    onReturnedRecordSelected: record => plugin.openReturnedRecord(record)
    onSentBackRefreshRequested: plugin.loadSentBack()
    onBackRequested: { plugin.screen = 'today'; plugin.visible = true; }
  }
  Timer { interval: 500; repeat: true; running: plugin.screen === 'today'; onTriggered: plugin.updateDownloadProgress() }
  WebOnlyScreen {
    anchors.fill: parent; visible: plugin.screen === 'web'; graphite: plugin.graphite
    onSignOutRequested: plugin.signOut()
  }
  ToolButton {
    id: todayButton; text: 'Today'; visible: plugin.token.length > 0 && plugin.screen !== 'today'
    onClicked: { plugin.screen = 'today'; plugin.loadToday(false); plugin.visible = true; }
  }
  Connections {
    target: cloudProjectsModel
    function onProjectAppended(projectId, hasError) {
      if (downloadIds.length > 0 && downloadIds[downloadIndex - 1] === projectId && !hasError) cloudProjectsModel.projectPackageAndDownload(projectId);
      else if (downloadIds.length > 0 && downloadIds[downloadIndex - 1] === projectId) plugin.downloadNext();
    }
    function onProjectDownloaded(projectId, projectName, projectOwner, hasError, error) { plugin.downloadNext(); }
    function onPushFinished(projectId, isDownloadingProject, hasError, error) {
      if (plugin.signOutAfterSync && !hasError) { plugin.signOutAfterSync = false; plugin.finishSignOut(); }
    }
  }
  Connections {
    target: iface.findItemByObjectName('overlayFeatureFormDrawer') ? iface.findItemByObjectName('overlayFeatureFormDrawer').featureForm : null
    function onSaved() { plugin.onFieldFormSaved(); }
  }
  Dialog {
    id: pendingDialog
    property string message: ''
    title: 'Pending changes';
    standardButtons: Dialog.Yes | Dialog.No
    onAccepted: {
      if (cloudProjectsModel && cloudProjectsModel.currentProjectId) {
        plugin.signOutAfterSync = true;
        cloudProjectsModel.projectPush(cloudProjectsModel.currentProjectId, true);
      } else plugin.finishSignOut();
    }
    onRejected: plugin.finishSignOut()
    contentItem: Text { text: pendingDialog.message; wrapMode: Text.Wrap; color: graphite.ink; padding: 18 }
  }
}
