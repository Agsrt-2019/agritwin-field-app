import QtQuick
import QtQuick.Controls
import org.qfield
import "logic.js" as Logic
import "api.js" as Api
import "field_logic.js" as FieldLogic

Item {
  id: plugin
  property var metrics: Metrics {}
  objectName: 'agritwinHomePlugin'
  // QField creates plugins without a visual parent: attach to the main window so the screens are drawn.
  parent: iface.mainWindow().contentItem
  anchors.fill: parent
  z: 9000
  focus: true
  Keys.onBackPressed: function(event) {
    if (pendingDialog.visible) return;
    if (plugin.screen === 'field' && divisionScreen.finishConfirmOpen) return;
    if (plugin.screen === 'field' && divisionScreen.dismissModalForBack()) { event.accepted = true; return; }
    if (plugin.screen === 'sync' || plugin.screen === 'me' || plugin.screen === 'map' || plugin.screen === 'field') { plugin.screen = 'today'; plugin.visible = true; event.accepted = true; }
  }
  property var graphite: Graphite {}
  property var cloudConnection: iface.findItemByObjectName('cloudConnection')
  property var cloudProjectsModel: iface.findItemByObjectName('cloudProjectsModel')
  property var config: ({})
  property string screen: 'signin'
  property var todayData: ({})
  property bool todayLoading: false
  property string todayError: ''
  property var downloadProgress: ({})
  property string mapProjectName: ''
  property bool hasLocalMapProject: !!fieldProjectId && !!(cloudProjectsModel && cloudProjectsModel.findProject(fieldProjectId) && cloudProjectsModel.findProject(fieldProjectId).localPath)
  property double mapDownloadProgress: {
    var projects = todayData.projects || [];
    for (var i = 0; i < projects.length; i++) {
      var value = projects[i], id = String(typeof value === 'string' ? value : (value.id || value.project_id || ''));
      var project = id && cloudProjectsModel ? cloudProjectsModel.findProject(id) : null;
      if (project && Number(project.status) === 2) return Number(project.downloadProgress || 0);
    }
    return -1;
  }
  property bool pendingProjectDownloading: {
    var project = pendingOpenProject && cloudProjectsModel ? cloudProjectsModel.findProject(pendingOpenProject) : null;
    return !!(project && Number(project.status) === 2);
  }
  property string mapDownloadStatus: cloudProjectsModel && cloudProjectsModel.isRefreshing ? 'Checking your available projects…' : 'Your project will appear here as soon as it is ready.'
  function fallbackMapPillLabel(isDownloading, pending) { return Logic.mapPillLabel(isDownloading, pending); }
  property double safeTop: iface.mainWindow() ? Number(iface.mainWindow().sceneTopMargin || 0) : 0
  property double safeBottom: iface.mainWindow() ? Number(iface.mainWindow().sceneBottomMargin || 0) : 0
  property var divisions: []
  property var downloadIds: []
  property int downloadIndex: 0
  property string token: ''
  property string username: ''
  property string fullName: ''
  property string selectedAssignment: ''
  property bool toolsMode: false
  property string mapDownloadError: ''
  property string cloudLoginError: ''
  property bool cloudNeedsSignIn: false
  property bool cloudLoginAttemptInFlight: false
  property double cloudLoginLastAttempt: 0
  property int cloudLoginBackoff: 3000
  property string pendingOpenProject: ''
  property bool downloadsStarted: false
  property string downloadInFlight: ''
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
  property int leaveFixes: 0
  property double leaveSince: 0
  property bool fieldLeft: false
  property var fieldGuide: ({ state: 0, headline: '', line: '', primary: '', secondary: '', canRecord: false })
  property string fieldStatus: 'Waiting for GPS…'
  property var activeDivision: null
  property var nearbyPlants: []
  property var chosenPlant: null
  property var currentFix: null
  property var fieldQueue: []
  property bool fieldSending: false
  property bool fieldOnline: false
  property var donePlants: ({})
  property string lastFixKey: ''
  property var returnedRecords: []
  property string outsideReason: ''
  property string fieldMessage: ''
  property string choiceLayerId: ''
  property string permitsLayerId: ''
  property string permitsFor: ''
  property var divisionLayerIds: []
  property string overlayProjectId: ''
  property string overlayAssignment: ''
  property bool zoomedDivision: false
  property bool positionActivationAttempted: false
  property string lastPositionEntry: ''
  property bool projectDirtyBeforeOverlay: false
  property bool changingTemporaryLayers: false
  readonly property real mapUiFreeTop: screen === 'field' ? divisionScreen.mapViewportTop : safeTop + 74
  readonly property real mapUiFreeBottom: screen === 'field' ? divisionScreen.mapViewportBottom : height - safeBottom - 110
  property var positionSource: iface.findItemByObjectName('positionSource')
  property bool autoSend: true
  Timer { interval: 2000; repeat: true; running: plugin.screen === 'field'; onTriggered: { plugin.evaluateFieldState(); plugin.ensureDivisionOverlay(); plugin.updateFieldLayers(); if (!plugin.isFeatureFormOpen() && !Qt.inputMethod.visible && !divisionScreen.pickerOpen && !divisionScreen.sentBackOpen && !divisionScreen.finishConfirmOpen && !plugin.activeFocus) plugin.forceActiveFocus(); } }
  Timer { interval: 3000; repeat: true; running: plugin.screen === 'field'; onTriggered: plugin.captureCurrentPosition() }
  Timer { interval: 10000; repeat: true; running: plugin.screen === 'field'; onTriggered: { plugin.persistQueue(); if (plugin.fieldGuide.canRecord) { if (plugin.autoSend) plugin.uploadPositions(); plugin.fetchMyPath(); } else plugin.sendWhereabouts(); plugin.ensureAutoPush(); if (Date.now() - plugin.fieldScopeCheckedAt > 120000) plugin.loadFieldScope(); } }
  Timer { interval: 60000; repeat: true; running: plugin.visible && plugin.screen === 'today'; onTriggered: plugin.loadToday(false) }
  Timer { id: cloudLoginTimeout; interval: 30000; repeat: false; onTriggered: { if (plugin.cloudLoginAttemptInFlight) { plugin.cloudLoginAttemptInFlight = false; plugin.cloudLoginError = 'No connection'; plugin.mapDownloadError = plugin.cloudLoginError; if (plugin.cloudConnection) plugin.cloudConnection.cancelLogin(); } } }

  Component.onCompleted: {
    iface.findItemByObjectName('welcomeScreen').visible = false;
    var mainWindow = iface.mainWindow();
    if (mainWindow && mainWindow.agritwinBuildEnabled !== undefined) mainWindow.agritwinHomePlugin = plugin;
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
    fullName = String(settings.value('agritwin/full_name', '') || '');
    home = String(settings.value('agritwin/home', '') || '');
    autoSend = String(settings.value('agritwin/auto_send', 'true')) !== 'false';
    try { fieldConfig = JSON.parse(String(settings.value('agritwin/field_config', '{}') || '{}')); } catch (e) {}
    if (token) {
      apiRoot = config.agritwinUrl + '/api/method/agritwin_fieldops.integrations.mobile_live.';
      screen = home || 'today';
      if (screen === 'today') loadToday(false);
      loadFieldConfig();
      if (cloudConnection) {
        cloudConnection.url = config.qfieldcloudUrl;
        cloudConnection.username = username;
        ensureCloudSession();
      }
    }
    iface.addItemToPluginsToolbar(todayButton);
  }

  function ensureCloudSession(forceRetry) {
    if (!cloudConnection) return false;
    if (cloudConnection.status === QfCloudConnection.LoggedIn) {
      cloudLoginAttemptInFlight = false;
      cloudLoginError = '';
      cloudNeedsSignIn = false;
      cloudLoginTimeout.stop();
      beginDownloads();
      return true;
    }
    if (cloudConnection.status === QfCloudConnection.Connecting && (!forceRetry || cloudLoginAttemptInFlight)) return false;
    if (cloudLoginAttemptInFlight) return false;
    if (cloudNeedsSignIn) return false;
    if (!cloudConnection.hasToken) {
      cloudNeedsSignIn = true;
      cloudLoginError = 'Sign in again to your field account.';
      mapDownloadError = cloudLoginError;
      return false;
    }
    if (!cloudConnection.isReachable) {
      cloudLoginError = 'No connection';
      mapDownloadError = cloudLoginError;
      return false;
    }
    var now = Date.now();
    if (!forceRetry && now - cloudLoginLastAttempt < cloudLoginBackoff) return false;
    cloudConnection.url = config.qfieldcloudUrl;
    cloudConnection.username = username;
    cloudLoginAttemptInFlight = true;
    cloudLoginLastAttempt = now;
    cloudConnection.login();
    cloudLoginTimeout.restart();
    return false;
  }

  function onCloudLoginFailed(reason) {
    cloudLoginTimeout.stop();
    cloudLoginAttemptInFlight = false;
    var message = String(reason || '');
    if (/expired|wrong username|wrong password|authentication/i.test(message)) {
      cloudNeedsSignIn = true;
      cloudLoginError = 'Sign in again to your field account.';
    } else {
      cloudLoginError = 'No connection';
      cloudLoginBackoff = Math.min(60000, Math.max(3000, cloudLoginBackoff * 2));
    }
    mapDownloadError = cloudLoginError;
  }

  function onApplicationResumed() {
    if (!plugin.token) return;
    ensureCloudSession();
    if (plugin.screen === 'today') plugin.loadToday(false);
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
      persistQueue();
      token = data.token || data.api_key || data.key;
      resetSessionState(false);
      username = data.qfield_username || data.username || user;
      fullName = String(data.full_name || user);
      home = Logic.homeFor(data);
      settings.setValue('agritwin/token', token);
      settings.setValue('agritwin/user', username);
      settings.setValue('agritwin/full_name', fullName);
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
    todayLoading = true;
    todayError = '';
    Api.get(config.agritwinUrl + '/api/method/agritwin_fieldops.mobile.today', token, function (status, payload) {
      todayLoading = false;
      if (status === 200 && payload) {
        todayData = payload.message || payload;
        divisions = plugin.divisionsWithMetadata(todayData);
        plugin.announceNewWork(divisions);
        updatedAt = new Date().toISOString();
        todayError = '';
        settings.setValue('agritwin/today', JSON.stringify(todayData));
        settings.setValue('agritwin/today_updated_at', updatedAt);
        beginDownloads();
      } else {
        try {
          updatedAt = String(settings.value('agritwin/today_updated_at', '') || '');
          todayData = JSON.parse(String(settings.value('agritwin/today', '{}')));
          divisions = plugin.divisionsWithMetadata(todayData);
          todayScreen.lastUpdated = updatedAt ? new Date(updatedAt).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : '';
        } catch (e) { divisions = []; }
        todayError = updatedAt ? '' : 'Could not load your assignments. Check your connection and try again.';
        if (showError && !updatedAt) signInScreen.errorText = todayError;
      }
    });
  }

  function divisionsWithMetadata(data) {
    var view = Logic.divisionsView(data, new Date().toISOString());
    var sourceDivisions = data && Array.isArray(data.divisions) ? data.divisions : (data && Array.isArray(data.assignments) ? data.assignments : []);
    return view.map(function (item) {
      var source = Logic.matchDivisionMetadata(item, sourceDivisions);
      if (source.done_count !== undefined) item.done_count = Number(source.done_count);
      else if (source.plants_done !== undefined) item.done_count = Number(source.plants_done);
      if (source.total_count !== undefined) item.total_count = Number(source.total_count);
      else if (source.plants_total !== undefined) item.total_count = Number(source.plants_total);
      else if (source.plant_count !== undefined) item.total_count = Number(source.plant_count);
      if (source.farm || source.farm_name) item.subtitle = String(source.farm || source.farm_name);
      var forms = source.forms || source.form_names || [];
      if (!Array.isArray(forms)) forms = [];
      item.forms = forms.map(function (form) { var name = typeof form === 'string' ? form : String(form.name || form.title || ''); name = name.replace(/_agritwin.*$/i, '').replace(/_/g, ' ').trim().toLowerCase(); return name ? name.charAt(0).toUpperCase() + name.slice(1) : ''; }).filter(function (name) { return name.length > 0; });
      return item;
    });
  }

  function announceNewWork(items) {
    var seen = [];
    try { seen = JSON.parse(String(settings.value('agritwin/seen_field_assignments', '[]') || '[]')); } catch (e) { seen = []; }
    var fresh = [];
    (items || []).forEach(function (item) {
      var status = String(item.badge || '');
      if (status !== 'To do' && status !== 'Sent back') return;
      var key = String(item.assignment || item.key || item.title || '') + '|' + status;
      if (seen.indexOf(key) < 0) fresh.push(item);
      if (seen.indexOf(key) < 0) seen.push(key);
    });
    settings.setValue('agritwin/seen_field_assignments', JSON.stringify(seen.slice(-200)));
    if (fresh.length && iface.mainWindow()) {
      var first = fresh[0];
      iface.mainWindow().displayToast((first.badge === 'Sent back' ? 'Sent back: ' : 'New work: ') + String(first.title || 'your division'));
    }
  }

  function beginDownloads() {
    if (cloudConnection && cloudConnection.status !== QfCloudConnection.LoggedIn) { downloadsStarted = false; ensureCloudSession(); return; }
    var inFlight = downloadInFlight;
    var localIds = [];
    var projectList = todayData.projects || [];
    for (var i = 0; i < projectList.length; i++) {
      var projectId = typeof projectList[i] === 'string' ? projectList[i] : (projectList[i].id || projectList[i].project_id);
      var project = cloudProjectsModel && projectId ? cloudProjectsModel.findProject(projectId) : null;
      if (project && (project.localPath || Number(project.status) === 2)) localIds.push(projectId);
    }
    downloadIds = Logic.downloadIdsToStart(todayData, localIds, inFlight);
    if (pendingOpenProject && downloadIds.indexOf(pendingOpenProject) >= 0 && !downloadInFlight) {
      downloadIds = [pendingOpenProject].concat(downloadIds.filter(function (id) { return String(id) !== String(pendingOpenProject); }));
      downloadIndex = 0;
    }
    downloadsStarted = true;
    downloadIndex = 0;
    var pendingModel = pendingOpenProject && cloudProjectsModel ? cloudProjectsModel.findProject(pendingOpenProject) : null;
    if (!downloadInFlight && pendingModel && Number(pendingModel.status) === 2) downloadInFlight = pendingOpenProject;
    if (!downloadInFlight) downloadNext();
  }

  function downloadNext() {
    if (!cloudProjectsModel || downloadIndex >= downloadIds.length) return;
    var id = downloadIds[downloadIndex++];
    downloadInFlight = String(id);
    cloudProjectsModel.appendProject(id);
  }
  function removeDownloadId(id) {
    var index = -1;
    for (var i = 0; i < downloadIds.length; i++) if (String(downloadIds[i]) === String(id)) { index = i; break; }
    if (index < 0) return;
    downloadIds = downloadIds.filter(function (candidate) { return String(candidate) !== String(id); });
    if (index < downloadIndex) downloadIndex = Math.max(0, downloadIndex - 1);
  }

  function updateDownloadProgress() {
    if (!cloudProjectsModel) return;
    var progress = {};
    for (var i = 0; i < divisions.length; i++) {
      var projectId = String(divisions[i].project || '');
      var project = projectId ? cloudProjectsModel.findProject(projectId) : null;
      if (project && Number(project.status) === 2) progress[projectId] = project.downloadProgress;
    }
    for (var j = 0; j < downloadIds.length; j++) {
      var candidate = cloudProjectsModel.findProject(String(downloadIds[j]));
      if (candidate && Number(candidate.status) === 2) progress[String(downloadIds[j])] = Number(candidate.downloadProgress || 0);
    }
    downloadProgress = progress;
    todayScreen.progressByProject = progress;
  }

  function openDivision(division) {
    var id = String(division.project || '');
    if (!id) { mapDownloadError = 'This division has no linked field map.'; return; }
    selectedAssignment = String(division.assignment || division.key || '');
    if (!cloudProjectsModel) { mapDownloadError = 'Project list is unavailable. Retry when connected.'; return; }
    var project = cloudProjectsModel.findProject(id);
    if (project && project.localPath) {
      var isLoaded = String(cloudProjectsModel.currentProjectId || '') === id;
      if (!isLoaded) {
        clearFieldLayers();
        iface.loadFile(project.localPath, project.name);
      }
      fieldProjectId = id;
      if (String(cloudProjectsModel.currentProjectId || '') !== id || !fieldQueue.length) {
        try { fieldQueue = JSON.parse(String(settings.value(fieldQueueKey(id), '[]') || '[]')); } catch (e) { fieldQueue = []; }
        lastFixKey = String(settings.value(fieldCursorKey(id), '') || '');
      }
      activeDivision = null;
      try { fieldScope = JSON.parse(String(settings.value('agritwin/field_scope/' + id, 'null') || 'null')); } catch (e) { fieldScope = null; }
      if (fieldScope) activeDivision = FieldLogic.scopeFeatureForAssignment(fieldScope, selectedAssignment);
      screen = 'field';
      activatePositioning('field');
      ensureDivisionOverlay();
      mapDownloadError = '';
      loadFieldScope();
    } else {
      pendingOpenProject = id;
      mapDownloadError = '';
      screen = 'map'; visible = true; activatePositioning('map');
      var alreadyQueued = downloadIds.some(function (downloadId) { return String(downloadId) === id; });
      if (!alreadyQueued) downloadIds = downloadIds.concat([id]);
      if (cloudConnection && cloudConnection.status !== QfCloudConnection.LoggedIn) { downloadInFlight = ''; mapDownloadError = ''; ensureCloudSession(); return; }
      if (id === downloadInFlight) return;
      if (downloadInFlight) return;
      if (project && Number(project.status) === 2) { downloadInFlight = id; return; }
      var queuedIndex = downloadIds.map(String).indexOf(id);
      if (queuedIndex < downloadIndex) downloadIndex = queuedIndex;
      else if (queuedIndex > downloadIndex) { downloadIds = downloadIds.slice(); downloadIds.splice(queuedIndex, 1); downloadIds.splice(downloadIndex, 0, id); }
      downloadNext();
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
      if (status !== 200) { fieldMessage = 'Offline. Your cached work is ready.'; return; }
      fieldScope = messageOf(payload) || null;
      var cloudUser = cloudConnection ? String(cloudConnection.username || username || '') : String(username || '');
      if (!fieldScope || !cloudUser || String(fieldScope.username || '').toLowerCase() !== cloudUser.toLowerCase()) {
        fieldMessage = 'Sign in to the matching field account to unlock assigned forms.';
        fieldScope = null; fieldScopeFresh = false;
        return;
      }
      fieldScopeFresh = true;
      fieldOnline = true;
      settings.setValue('agritwin/field_scope/' + fieldProjectId, JSON.stringify(fieldScope));
      activeDivision = FieldLogic.scopeFeatureForAssignment(fieldScope, selectedAssignment);
      var visitKey = String(fieldScope && fieldScope.tracks_since || '');
      var doneKey = 'agritwin/plants_done/' + fieldProjectId;
      if (String(settings.value(doneKey + '/visit', '') || '') !== visitKey) {
        donePlants = ({}); settings.setValue(doneKey, '{}'); settings.setValue(doneKey + '/visit', visitKey);
      } else {
        try { donePlants = JSON.parse(String(settings.value(doneKey, '{}') || '{}')); } catch (e) { donePlants = ({}); }
      }
      (fieldScope.divisions || []).forEach(function (feature) {
        var props = feature.properties || {}, progress = FieldLogic.plantsProgress(feature, donePlants);
        if (!progress) return;
        var row = divisions.filter(function (entry) { return String(entry.assignment) === String(props.assignment || ''); })[0];
        if (row) { row.done_count = progress.done; row.total_count = progress.total; }
      });
      divisions = divisions.slice();
      divisionScreen.plantGateOpen = !!(activeDivision && !(activeDivision.properties.plants || []).length);
      ensureDivisionOverlay();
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
    if (!fieldScope || !Array.isArray(fieldScope.divisions)) { fieldReady = false; fieldGuide = FieldLogic.guideState({ hasWork: false }); return; }
    if (!fieldScope.divisions.length) { fieldReady = false; activeDivision = null; fieldGuide = FieldLogic.guideState({ hasWork: false, allDone: true }); return; }
    var locInfo = positionSource && positionSource.active ? positionSource.positionInformation : null;
    var locValid = !!(locInfo && locInfo.latitudeValid && locInfo.longitudeValid);
    var loc = locValid ? { lat: Number(locInfo.latitude), lon: Number(locInfo.longitude) } : null;
    currentFix = loc;
    if (loc) {
      var candidates = fieldScope.divisions.map(function (f) { return { feature:f, hit:FieldLogic.distanceToDivision(f, loc.lat, loc.lon) }; }).sort(function (a,b) { return a.hit.d-b.hit.d; });
      var current = candidates.filter(function (x) { return x.feature === activeDivision; })[0];
      if (!activeDivision || !current || candidates[0].hit.d < current.hit.d - 1) activeDivision = candidates[0].feature;
    }
    if (!activeDivision) activeDivision = fieldScope.divisions[0];
    var edge = loc ? FieldLogic.distanceToDivision(activeDivision, loc.lat, loc.lon) : { d:-1, lat:0, lon:0 };
    var dist = edge.d;
    var rules = fieldScope;
    var readyResult = FieldLogic.evaluateReadiness({ ready:fieldReady, leaveFixes:leaveFixes, leaveSince:leaveSince }, { valid:locValid, accuracy:locInfo && locInfo.haccValid ? locInfo.hacc : NaN, time:Date.now() }, dist, rules);
    fieldReady = readyResult.ready; leaveFixes = readyResult.leaveFixes || 0; leaveSince = readyResult.leaveSince || 0;
    if (readyResult.reasonCode === 'left') fieldLeft = true;
    else if (fieldReady) fieldLeft = false;
    var props = activeDivision.properties || {}, plantsList = props.plants || [];
    if (loc && plantsList.length) {
      nearbyPlants = FieldLogic.nearestPlants(plantsList.map(function (p) { return { id:p.id, lat:p.lat, lon:p.lon, r:p.r, last_checked:p.last_checked || p.last_checked_at || '', done:!!p.done || !!donePlants[p.id] }; }), loc.lat, loc.lon, 4).map(function (p) { p.bearing=FieldLogic.bearingDegrees(loc,{lat:p.lat,lon:p.lon}); return p; });
      if (chosenPlant) { var chosen=plantsList.filter(function(p){return String(p.id)===String(chosenPlant.id);})[0]; if(chosen) { chosenPlant=FieldLogic.nearestPlants([chosen],loc.lat,loc.lon,1)[0]; divisionScreen.plantGateOpen=FieldLogic.plantGate({open:divisionScreen.plantGateOpen,outsideReason:outsideReason},chosenPlant.distance_m,chosenPlant.radius_m,isFeatureFormOpen()).open || !!outsideReason || isFeatureFormOpen(); } }
    }
    var bearing = loc && dist > 0 ? FieldLogic.compass(loc.lat,loc.lon,edge.lat,edge.lon) : '';
    fieldGuide = FieldLogic.guideState({ hasWork:true, division:String(props.division_label || props.label || props.division_name || 'your division'), distance:dist, direction:bearing,
      accuracy:locInfo && locInfo.haccValid ? locInfo.hacc : -1, maxAccuracy:rules.max_accuracy_meters, fix:locValid, locationOff:!positionSource || !positionSource.active,
      arrived:fieldReady, almost:readyResult.reasonCode==='gps_improve', gpsLost:readyResult.reasonCode==='gps_lost', wasReady:fieldReady || readyResult.reasonCode==='gps_lost', left:fieldLeft,
      plants:plantsList.length>0, chosen:!!chosenPlant, tree:chosenPlant ? String(chosenPlant.id).replace(/^[^-]+-/,'') : '', treeNear:!!(chosenPlant && divisionScreen.plantGateOpen), outsideReason:!!outsideReason,
      formOpen:isFeatureFormOpen(), recorded:!!fieldMessage && fieldMessage.indexOf('Saved')===0, offline:!fieldOnline, sent:false,
      progress:Math.max(0,plantsList.length-divisionDoneCount())+' of '+plantsList.length+' left', nearestTree:nearbyPlants.length ? String(nearbyPlants[0].id).replace(/^[^-]+-/,'')+', '+Math.round(nearbyPlants[0].distance_m)+' m' : '' });
    fieldStatus = fieldGuide.headline;
    divisionScreen.plantGateOpen = fieldGuide.canRecord && (!plantsList.length || divisionScreen.plantGateOpen || !!outsideReason);
    updateFieldLayers();
  }
  function choosePlant(plant) {
    chosenPlant = plant;
    outsideReason = '';
    divisionScreen.plantGateOpen = FieldLogic.plantGate({ open: false }, plant.distance_m, plant.radius_m, isFeatureFormOpen()).open;
    if (isFieldProjectLoaded()) drawDivisionLayers(false);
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
      if (choiceLayerId) removeTemporaryLayer(choiceLayerId);
      var layer = LayerUtils.memoryLayerFromJsonString('Chosen plant', JSON.stringify({ type: 'FeatureCollection', features: [{ type: 'Feature', geometry: { type: 'Point', coordinates: [chosenPlant.lon, chosenPlant.lat] }, properties: { plant_id: chosenPlant.id, outside_reason: outsideReason } }] }), CoordinateReferenceSystemUtils.wgs84Crs());
      if (layer) { layer.readOnly = true; addTemporaryLayer(layer); choiceLayerId = layer.id; }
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
    if (!qgisProject || !fieldScope || !isFieldProjectLoaded()) return;
    var permits = fieldScope.edit_permits || { allow: [], lock: [] };
    var permitKey = JSON.stringify(permits);
    if (permitKey !== permitsFor || !permitsLayerId) {
      permitsFor = permitKey;
      try {
        if (permitsLayerId) removeTemporaryLayer(permitsLayerId);
        var features = [];
        (permits.allow || []).forEach(function (t) { features.push({ type: 'Feature', geometry: { type: 'Point', coordinates: [0, 0] }, properties: { t: t, kind: 'allow' } }); });
        (permits.lock || []).forEach(function (t) { features.push({ type: 'Feature', geometry: { type: 'Point', coordinates: [0, 0] }, properties: { t: t, kind: 'lock' } }); });
        features.push({ type: 'Feature', geometry: { type: 'Point', coordinates: [0, 0] }, properties: { t: '', kind: 'none' } });
        var permitsLayer = LayerUtils.memoryLayerFromJsonString('Edit permits', JSON.stringify({ type: 'FeatureCollection', features: features }), CoordinateReferenceSystemUtils.wgs84Crs());
        if (permitsLayer) { permitsLayer.readOnly = true; permitsLayer.flags = permitsLayer.flags | 8; addTemporaryLayer(permitsLayer); permitsLayerId = permitsLayer.id; }
      } catch (e) { fieldMessage = 'Record edit permissions could not be refreshed.'; }
    }
    var activeIds = divisionIdsAtPosition(fieldScope.divisions || [], currentFix);
    if (!activeIds.length && activeDivision) activeIds = [activeDivision.properties.division_id];
    var scoped = FieldLogic.formScope(fieldScope, fieldGuide.canRecord ? activeIds : [], fieldGuide.canRecord, divisionScreen.plantGateOpen, fieldScope.username);
    scoped.forEach(function (rule) {
      var layer = qgisProject.mapLayer(rule.layer_id);
      if (!layer) return;
      try { layer.subsetString = rule.filter; layer.readOnly = !rule.editable; } catch (e) {}
      try { layer.flags = rule.visible ? layer.flags & ~8 : layer.flags | 8; } catch (e) {}
    });
  }
  function clearFieldLayers() {
    if (!qgisProject) return;
    [choiceLayerId, permitsLayerId].concat(divisionLayerIds).forEach(function (id) { if (id) removeTemporaryLayer(id); });
    choiceLayerId = ''; permitsLayerId = ''; divisionLayerIds = []; permitsFor = ''; overlayProjectId = ''; overlayAssignment = ''; zoomedDivision = false;
  }
  function isFieldProjectLoaded() {
    return !!(fieldScope && fieldProjectId && cloudProjectsModel && String(cloudProjectsModel.currentProjectId || '') === String(fieldProjectId));
  }
  function ensureDivisionOverlay() {
    if (!isFieldProjectLoaded()) return;
    if (overlayProjectId === String(fieldProjectId) && overlayAssignment === String(selectedAssignment)) return;
    drawDivisionLayers(true);
  }
  function preserveProjectDirty(action) {
    if (!qgisProject) { action(); return; }
    var wasDirty = projectDirtyBeforeOverlay;
    changingTemporaryLayers = true;
    try { action(); } finally { if (qgisProject.setDirty) qgisProject.setDirty(wasDirty); projectDirtyBeforeOverlay = wasDirty; changingTemporaryLayers = false; }
  }
  function addTemporaryLayer(layer) { preserveProjectDirty(function () { ProjectUtils.addMapLayer(qgisProject, layer); }); }
  function removeTemporaryLayer(layerId) { preserveProjectDirty(function () { ProjectUtils.removeMapLayer(qgisProject, layerId); }); }
  function drawDivisionLayers(zoom) {
    if (!qgisProject || !isFieldProjectLoaded()) return;
    if (overlayProjectId && (overlayProjectId !== fieldProjectId || overlayAssignment !== selectedAssignment)) clearFieldLayers();
    overlayProjectId = fieldProjectId;
    overlayAssignment = selectedAssignment;
    divisionLayerIds.forEach(function (id) { removeTemporaryLayer(id); });
    divisionLayerIds = [];
    (fieldScope.divisions || []).forEach(function (feature) {
      var props = feature.properties || {}, title = String(props.division_label || props.label || props.division_name || props.division_id || 'Division');
      try {
        var rings = [];
        function collectRings(geometry) {
          var polygons = geometry && geometry.type === 'Polygon' ? [geometry.coordinates] : geometry && geometry.type === 'MultiPolygon' ? geometry.coordinates : [];
          polygons.forEach(function (polygon) { (polygon || []).forEach(function (ring) { if (ring && ring.length > 1) rings.push({ type: 'Feature', geometry: { type: 'LineString', coordinates: ring }, properties: { division_id: String(props.division_id || ''), assignment: String(props.assignment || '') } }); }); });
        }
        collectRings(feature.geometry);
        var boundary = rings.length ? LayerUtils.memoryLayerFromJsonString('Division boundary - ' + title, JSON.stringify({ type: 'FeatureCollection', features: rings }), CoordinateReferenceSystemUtils.wgs84Crs()) : null;
        if (boundary) { boundary.readOnly = true; LayerUtils.styleAgriTwinOverlay(boundary, false); addTemporaryLayer(boundary); divisionLayerIds.push(boundary.id); if (zoom && !zoomedDivision && String(props.assignment || '') === selectedAssignment) { var canvas = iface.mapCanvas(); if (canvas && canvas.mapSettings) LayerUtils.zoomToAgriTwinDivision(boundary, canvas.mapSettings, divisionScreen.mapViewportTop, divisionScreen.mapViewportBottom, 24); zoomedDivision = true; } }
        var plants = String(props.assignment || '') === String(selectedAssignment) ? (props.plants || []).map(function (p) { var recorded = !!(p.done || donePlants[p.id]); return { type: 'Feature', geometry: { type: 'Point', coordinates: [Number(p.lon), Number(p.lat)] }, properties: { plant_id: String(p.id || ''), done: recorded, style: chosenPlant && String(chosenPlant.id) === String(p.id) ? 'selected' : recorded ? 'recorded' : 'todo' } }; }) : [];
        if (plants.length) { var plantLayer = LayerUtils.memoryLayerFromJsonString('Division plants - ' + title, JSON.stringify({ type: 'FeatureCollection', features: plants }), CoordinateReferenceSystemUtils.wgs84Crs()); if (plantLayer) { plantLayer.readOnly = true; LayerUtils.styleAgriTwinOverlay(plantLayer, true); addTemporaryLayer(plantLayer); divisionLayerIds.push(plantLayer.id); } }
      } catch (e) { fieldMessage = 'Division boundary could not be shown.'; }
    });
  }
  function activatePositioning(entry) {
    if (!Logic.shouldActivatePositioning(lastPositionEntry, entry)) return;
    lastPositionEntry = entry;
    var positioning = iface.findItemByObjectName('positioningSettings');
    positionActivationAttempted = !!(positioning && positioning.positioningActivated);
    if (positioning && !positioning.positioningActivated && !positionActivationAttempted) { positioning.positioningActivated = true; positionActivationAttempted = true; }
    if (entry === 'field' && (!positioning || !positioning.positioningActivated)) fieldStatus = 'Allow location to continue';
  }
  function retryPositioning() {
    var positioning = iface.findItemByObjectName('positioningSettings');
    if (!positioning) return;
    positioning.positioningActivated = false;
    positionActivationAttempted = false;
    lastPositionEntry = '';
    activatePositioning('field');
  }
  function resetSessionState(clearField) {
    downloadsStarted = false; downloadIds = []; downloadIndex = 0; downloadInFlight = ''; pendingOpenProject = ''; selectedAssignment = ''; activeDivision = null; fieldScope = null; fieldScopeFresh = false; fieldProjectId = ''; divisions = []; todayData = ({}); donePlants = ({}); returnedRecords = []; updatedAt = ''; todayError = ''; todayLoading = false; mapDownloadError = ''; downloadProgress = ({}); chosenPlant = null; nearbyPlants = []; currentFix = null; fieldReady = false; fieldSending = false; fieldMessage = ''; lastFixKey = ''; outsideReason = ''; returnedRecords = []; lastPositionEntry = ''; positionActivationAttempted = false;
    fieldQueue = [];
    clearFieldLayers();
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
    ensureAutoPush();
    Qt.callLater(function() { pushNow(); });
    if (chosenPlant) {
      donePlants[chosenPlant.id] = true;
      settings.setValue('agritwin/plants_done/' + fieldProjectId, JSON.stringify(donePlants));
      fieldMessage = 'Saved - next plant';
      if (currentFix && activeDivision) {
        var next = FieldLogic.nextPlant(activeDivision.properties.plants || [], chosenPlant.id, donePlants, currentFix.lat, currentFix.lon);
        chosenPlant = next ? FieldLogic.nearestPlants([next], currentFix.lat, currentFix.lon, 1)[0] : null;
        outsideReason = '';
        divisionScreen.plantGateOpen = !!(chosenPlant && chosenPlant.distance_m <= chosenPlant.radius_m);
        if (chosenPlant) showChosenPlant();
      }
      if (isFieldProjectLoaded()) { divisionLayerIds.slice().forEach(function (id) { removeTemporaryLayer(id); }); divisionLayerIds = []; overlayProjectId = ''; ensureDivisionOverlay(); }
    }
    loadSentBack();
  }
  function persistQueue() {
    if (!fieldProjectId) return;
    settings.setValue(fieldQueueKey(fieldProjectId), JSON.stringify(fieldQueue));
    settings.setValue(fieldCursorKey(fieldProjectId), lastFixKey);
  }
  function sendWhereabouts() {
    if (!fieldProjectId || !fieldScope || !positionSource || !positionSource.active) return;
    var info = positionSource.positionInformation;
    if (!info || !info.latitudeValid || !info.longitudeValid) return;
    var point = { t:Date.now(), lat:Number(info.latitude), lon:Number(info.longitude), acc:info.haccValid?Number(info.hacc):null, spd:info.speedValid?Number(info.speed):null, r:0 };
    Api.postJson(mobileLive('app_ingest'), { project_id:fieldProjectId, points:[point] }, token, function(status) { fieldOnline = status === 200; });
  }
  function ensureAutoPush() {
    var project = cloudProjectsModel && cloudProjectsModel.currentProject;
    if (!project) return;
    try { if (!project.autoPushEnabled) project.autoPushEnabled=true; if (project.autoPushIntervalMins !== 2) project.autoPushIntervalMins=2; } catch (e) {}
  }
  function pushNow() {
    var project = cloudProjectsModel && cloudProjectsModel.currentProject;
    if (project) { try { project.push(false); } catch (e) {} }
  }
  function uploadPositions() {
    if (!fieldProjectId || !fieldQueue.length || fieldSending) return;
    var batch = fieldQueue.slice(0, 500);
    fieldSending = true;
    Api.postJson(mobileLive('app_ingest'), { project_id: fieldProjectId, points: batch }, token, function (status, payload) {
      fieldSending = false;
      fieldQueue = FieldLogic.flushBatch(fieldQueue, status === 200);
      fieldOnline = status === 200;
      persistQueue();
    });
  }
  function fetchMyPath() {
    if (!fieldProjectId) return;
    Api.postJson(mobileLive('app_my_path'), { project_id: fieldProjectId }, token, function (status, payload) {
      if (status === 200) { divisionScreen.cleanedPath = (messageOf(payload) || {}).segments || []; divisionScreen.pathUntil = (messageOf(payload) || {}).until_ms || 0; }
    });
  }

  function nearbyPlantCount() {
    if (!activeDivision || !currentFix) return 0;
    var plants = activeDivision.properties.plants || [];
    return plants.filter(function (plant) { return distanceMeters(currentFix, { lat: Number(plant.lat), lon: Number(plant.lon) }) <= 10; }).length;
  }
  function divisionDoneCount() {
    if (!activeDivision || !activeDivision.properties || !activeDivision.properties.plants) return 0;
    var done = donePlants || {}, plants = activeDivision.properties.plants;
    return plants.filter(function (p) { return !!p.done || !!done[p.id]; }).length;
  }
  function openFieldDirections() {
    if (!activeDivision) return;
    var point = currentFix ? FieldLogic.distanceToDivision(activeDivision, currentFix.lat, currentFix.lon) : null;
    if (!point || !isFinite(point.lat) || !isFinite(point.lon)) return;
    Qt.openUrlExternally('https://www.google.com/maps/dir/?api=1&travelmode=walking&destination=' + Number(point.lat).toFixed(6) + ',' + Number(point.lon).toFixed(6));
  }
  function openSync() {
    if (!fieldProjectId || !fieldQueue.length) {
      var projects = todayData.projects || [];
      for (var i = 0; i < projects.length; i++) {
        var id = typeof projects[i] === 'string' ? projects[i] : (projects[i].id || projects[i].project_id);
        if (!id) continue;
        var cached = [];
        try { cached = JSON.parse(String(settings.value(fieldQueueKey(String(id)), '[]') || '[]')); } catch (e) {}
        if (cached.length) { fieldProjectId = String(id); fieldQueue = cached; break; }
      }
    }
    screen = 'sync'; visible = true;
  }
  function navigateTo(destination) {
    if (destination === 'today') { screen = 'today'; visible = true; loadToday(false); }
    else if (destination === 'map') openMap();
    else if (destination === 'sync') openSync();
    else if (destination === 'me') { screen = 'me'; visible = true; }
  }
  function openMap() {
    var loaded = !!(activeDivision && fieldProjectId && cloudProjectsModel && String(cloudProjectsModel.currentProjectId || '') === String(fieldProjectId));
    if (loaded) { screen = 'field'; visible = true; activatePositioning('field'); return; }
    var selected = Logic.divisionForMap(divisions, false, selectedAssignment);
    var openDivisions = divisions.filter(function (division) { return division.badge !== 'Submitted'; });
    if (selected || openDivisions.length) { openDivision(selected || openDivisions[0]); }
    else {
      var opened = false;
      if (cloudProjectsModel) {
        for (var i = 0; i < cloudProjectsModel.rowCount(); i++) {
          var row = cloudProjectsModel.index(i, 0), id = String(cloudProjectsModel.data(row, QfCloudProjectsModel.IdRole) || ''), project = id ? cloudProjectsModel.findProject(id) : null;
          if (project && project.localPath) { if (String(cloudProjectsModel.currentProjectId || '') !== id) iface.loadFile(project.localPath, project.name); fieldProjectId = id; mapProjectName = String(project.name || ''); opened = true; break; }
        }
      }
      screen = 'map'; visible = true; activatePositioning('map');
      if (!opened && cloudProjectsModel) cloudProjectsModel.refreshProjectsList(true, 0);
    }
  }
  function pendingQueueCount() {
    var ids = todayData.projects || [], total = 0;
    ids.forEach(function (value) {
      var id = typeof value === 'string' ? value : (value.id || value.project_id);
      if (!id) return;
      if (String(id) === fieldProjectId) total += fieldQueue.length;
      else { try { total += JSON.parse(String(settings.value(fieldQueueKey(String(id)), '[]') || '[]')).length; } catch (e) {} }
    });
    return total || fieldQueue.length;
  }
  function openQfieldTool(tool) {
    var main = iface.mainWindow();
    var byName = function (name) { return iface.findItemByObjectName(name); };
    var showMainMenu = function () { var menu = byName('mainMenu'); if (menu) menu.popup(main ? main.width / 2 : 0, main ? main.height / 2 : 0); };
    plugin.screen = 'today'; plugin.toolsMode = true; plugin.visible = false;
    if (tool === 'GPS & position details') {
      var ps = byName('positioningSettings'); if (ps) ps.showPositionInformation = true;
      var drawer = byName('informationDrawer'); if (drawer) drawer.visible = true;
      return;
    }
    if (tool === 'Layers & legend') { var dash = byName('dashBoard'); if (dash) dash.open(); else showMainMenu(); return; }
    if (tool === 'Measure') { if (main && main.activateMeasurementMode) main.activateMeasurementMode(); else showMainMenu(); return; }
    if (tool === 'Navigate to a point' || tool === 'Search') { var locator = byName('locatorItem'); if (locator) locator.state = 'on'; else showMainMenu(); return; }
    if (tool === 'Bookmarks') { var menu = byName('mainMenu'); if (menu) menu.close(); var dash2 = byName('dashBoard'); if (dash2) dash2.close(); var bookmarks = byName('bookmarkList'); if (bookmarks) bookmarks.show(); else showMainMenu(); return; }
    if (tool === 'Tracking') { var tracker = byName('trackerSettings'); if (tracker) { tracker.prepareSettings(); if (tracker.availableLayersCount > 0) tracker.open(); else showMainMenu(); } else showMainMenu(); return; }
    if (tool === 'Snapping & drawing aids' || tool === 'Settings') { var settingsPage = byName('qfieldSettings'); if (settingsPage) { settingsPage.reset(); settingsPage.visible = true; } else showMainMenu(); return; }
    if (tool === 'Message log') { var log = byName('messageLog'); if (log) log.visible = true; else showMainMenu(); return; }
    if (tool === 'About AgriTwin') { if (main && main.openAgriTwinAbout) main.openAgriTwinAbout(); else showMainMenu(); return; }
    showMainMenu();
  }

  function returnFromTools() { toolsMode = false; screen = 'today'; visible = true; }

  function requestSignInAgain() { persistQueue(); toolsMode = false; screen = 'signin'; visible = true; }

  function mapStateHeading() {
    if (cloudConnection && cloudConnection.status === QfCloudConnection.Connecting) return 'Connecting';
    if (mapDownloadError) return cloudLoginError ? 'Could not download map' : 'Could not download map';
    if (pendingProjectDownloading) return 'Downloading map %1%'.arg(Math.round(mapDownloadProgress * 100));
    if (pendingOpenProject) return 'Preparing map';
    return 'Preparing map';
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
    persistQueue();
    settings.remove('agritwin/token');
    settings.remove('agritwin/user');
    settings.remove('agritwin/full_name');
    settings.remove('agritwin/home');
    settings.remove('agritwin/today');
    settings.remove('agritwin/today_updated_at');
    token = ''; username = ''; fullName = ''; home = ''; resetSessionState(true); screen = 'signin'; visible = true;
    if (cloudConnection) cloudConnection.logout();
  }

  Rectangle { anchors.fill: parent; color: graphite.night; visible: plugin.screen !== 'field' && plugin.screen !== 'map'; z: 0 }
  SignInScreen {
    id: signInScreen; anchors.fill: parent; visible: plugin.screen === 'signin'; graphite: plugin.graphite; safeTop: plugin.safeTop; safeBottom: plugin.safeBottom; initialUsername: plugin.username; z: 1
    onSignInRequested: (user, pass) => plugin.signIn(user, pass)
  }
  TodayScreen {
    id: todayScreen; anchors.fill: parent; visible: plugin.screen === 'today' || plugin.screen === 'farm'; graphite: plugin.graphite; divisions: plugin.divisions; z: 1
    safeTop: plugin.safeTop; safeBottom: plugin.safeBottom; loading: plugin.todayLoading; errorText: plugin.todayError
    workerName: String(plugin.fullName || plugin.todayData.worker_name || plugin.todayData.full_name || plugin.username || '')
    guide: plugin.fieldGuide
    queueCount: plugin.pendingQueueCount()
    plantsToday: Object.keys(plugin.donePlants || {}).length
    active: plugin.divisions.filter(function (d) { return d.badge === 'In progress'; })[0] || plugin.divisions.filter(function (d) { return d.badge !== 'Submitted'; })[0] || null
    onRefreshRequested: plugin.loadToday(false)
    onDivisionSelected: division => plugin.openDivision(division)
    onSignOutRequested: plugin.signOut()
    onSyncRequested: plugin.openSync()
    onNavigationRequested: destination => plugin.navigateTo(destination)
  }
  DivisionMapScreen {
    id: divisionScreen; anchors.fill: parent; visible: plugin.screen === 'field'; graphite: plugin.graphite; safeTop: plugin.safeTop; safeBottom: plugin.safeBottom; positionSource: plugin.positionSource; z: 1
    onVisibleChanged: if (visible && !plugin.isFeatureFormOpen() && !Qt.inputMethod.visible) Qt.callLater(function () { if (divisionScreen.visible && !plugin.isFeatureFormOpen() && !Qt.inputMethod.visible) plugin.forceActiveFocus(); })
    divisions: plugin.fieldScope ? plugin.fieldScope.divisions || [] : []; selected: plugin.activeDivision
    ready: plugin.fieldReady; statusText: plugin.fieldStatus; plants: plugin.nearbyPlants; chosenPlant: plugin.chosenPlant
    guide: plugin.fieldGuide
    formLayers: plugin.formChoices(); returnedRecords: plugin.returnedRecords; fieldMessage: plugin.fieldMessage
    positionPoints: plugin.fieldQueue; mapSettings: iface.mapCanvas() ? iface.mapCanvas().mapSettings : null; currentFix: plugin.currentFix; queueLength: plugin.fieldQueue.length; doneCount: plugin.divisionDoneCount(); totalCount: plugin.activeDivision && plugin.activeDivision.properties.plants ? plugin.activeDivision.properties.plants.length : 0; nearbyCount: plugin.nearbyPlantCount()
    onSyncRequested: plugin.openSync()
    onNavigationRequested: destination => plugin.navigateTo(destination)
    onPlantPickerRequested: {
      if (!plugin.fieldGuide.canRecord) return;
      if (!plugin.chosenPlant) {
        var inRange = plugin.nearbyPlants.filter(function (p) { return !p.done && p.distance_m <= p.radius_m; });
        if (inRange.length) plugin.choosePlant(inRange[0]);
      }
    }
    onPlantSelected: plant => { if (plugin.fieldGuide.canRecord) plugin.choosePlant(plant) }
    onFormRequested: (plant, reason, layerId) => plugin.requestPlantForm(plant, reason, layerId)
    onDivisionSelected: division => { plugin.activeDivision = division; plugin.selectedAssignment = String((division.properties || {}).assignment || ''); plugin.chosenPlant = null; plugin.outsideReason = ''; divisionScreen.plantGateOpen = !(division.properties.plants || []).length; plugin.ensureDivisionOverlay(); plugin.updateFieldLayers(); }
    onFinishRequested: division => plugin.finishDivision(division)
    onDirectionsRequested: plugin.openFieldDirections()
    onReturnedRecordSelected: record => plugin.openReturnedRecord(record)
    onSentBackRefreshRequested: plugin.loadSentBack()
    onBackRequested: { plugin.screen = 'today'; plugin.visible = true; }
    onRetryPositioningRequested: plugin.retryPositioning()
  }
  Item {
    id: fallbackMap; anchors.fill: parent; visible: plugin.screen === 'map'; z: 1
    Rectangle { anchors.fill: parent; color: plugin.graphite.night; enabled: false }
    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 20; anchors.topMargin: plugin.safeTop + 16; height: 46; radius: 23; color: plugin.graphite.night; border.color: plugin.graphite.nightLine
      Row { anchors.centerIn: parent; spacing: 8
        Rectangle { width: 8; height: 8; radius: 4; color: plugin.graphite.leaf; anchors.verticalCenter: parent.verticalCenter }
        Text { objectName: 'mapDownloadPill'; text: plugin.fallbackMapPillLabel(plugin.pendingProjectDownloading, !!plugin.pendingOpenProject); color: plugin.graphite.nightInk; font.pixelSize: 13; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
      }
    }
    Rectangle { anchors.left: parent.left; anchors.top: parent.top; anchors.leftMargin: plugin.metrics.screenMargin; anchors.topMargin: plugin.safeTop + 74; width: Math.max(160, Math.min(260, parent.width - plugin.metrics.screenMargin * 2 - plugin.metrics.touch - plugin.metrics.cardGap)); height: positionSummary.implicitHeight + plugin.metrics.cardGap * 2; radius: 18; color: plugin.graphite.night2; border.color: plugin.graphite.nightLine
      Column { id: positionSummary; anchors.fill: parent; anchors.margins: 12; spacing: 4
        Text { text: 'POSITION'; color: plugin.graphite.nightMuted; font.pixelSize: 10; font.letterSpacing: 1 }
        Text { text: plugin.positionSource && plugin.positionSource.positionInformation && plugin.positionSource.positionInformation.latitudeValid && plugin.positionSource.positionInformation.longitudeValid ? Number(plugin.positionSource.positionInformation.latitude).toFixed(5) + ', ' + Number(plugin.positionSource.positionInformation.longitude).toFixed(5) : 'Waiting for GPS'; color: plugin.graphite.nightInk; font.pixelSize: 13; elide: Text.ElideRight; width: parent.width }
      }
    }
    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: mapNav.top; anchors.bottomMargin: 12; width: Math.min(parent.width - 40, 360); height: downloadCard.implicitHeight + 36; radius: 22; color: plugin.graphite.night2; border.color: plugin.graphite.nightLine; visible: !plugin.hasLocalMapProject
      Column { id: downloadCard; anchors.fill: parent; anchors.margins: 18; spacing: 8
        Text { text: plugin.mapStateHeading(); color: plugin.graphite.nightInk; font.pixelSize: 18; font.bold: true; wrapMode: Text.Wrap; width: parent.width }
        Text { text: plugin.cloudLoginError || plugin.mapDownloadError || (plugin.pendingProjectDownloading ? 'The map will open as soon as the download finishes.' : plugin.pendingOpenProject ? 'Preparing your assigned field map.' : 'It appears here once your supervisor assigns a division.'); color: plugin.graphite.nightMuted; font.pixelSize: 13; wrapMode: Text.Wrap; width: parent.width }
        ProgressBar { visible: !!plugin.pendingProjectDownloading && !plugin.mapDownloadError && plugin.mapDownloadProgress >= 0; width: parent.width; indeterminate: false; value: Math.max(0, Math.min(1, plugin.mapDownloadProgress)) }
        Button { visible: !!plugin.mapDownloadError; text: plugin.cloudNeedsSignIn ? 'Sign in again' : 'Retry'; height: 48; background: Rectangle { radius: 24; color: plugin.graphite.leaf } contentItem: Text { text: parent.text; color: plugin.graphite.night; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter } onClicked: { if (plugin.cloudNeedsSignIn) { plugin.requestSignInAgain(); return; } plugin.mapDownloadError = ''; plugin.cloudLoginError = ''; plugin.ensureCloudSession(true); var d = plugin.divisions.filter(function (x) { return x.assignment === plugin.selectedAssignment; })[0]; if (d) plugin.openDivision(d); } }
      }
    }
    BottomNav { id: mapNav; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: plugin.safeBottom + 16; width: parent.width; graphite: plugin.graphite; current: 'map'; onNavigate: destination => plugin.navigateTo(destination) }
  }
  Column {
    visible: plugin.screen === 'map' || plugin.screen === 'field'
    z: 20
    anchors.right: parent.right
    anchors.rightMargin: (iface.mainWindow() ? iface.mainWindow().sceneRightMargin : 0) + plugin.metrics.screenMargin
    anchors.top: parent.top
    anchors.topMargin: plugin.safeTop + 74
    spacing: plugin.metrics.cardGap
    Repeater {
      model: [{ glyph: '◎', action: 'locate' }, { glyph: '+', action: 'in' }, { glyph: '−', action: 'out' }]
      delegate: Rectangle {
        required property var modelData
        width: plugin.metrics.touch; height: plugin.metrics.touch; radius: plugin.metrics.touch / 2
        color: plugin.graphite.night2; border.color: plugin.graphite.nightLine
        Text { anchors.centerIn: parent; text: parent.modelData.glyph; color: plugin.graphite.nightInk; font.pixelSize: parent.modelData.action === 'locate' ? 25 : 26; font.bold: true }
        TapHandler {
          onTapped: {
            var main = iface.mainWindow(), canvas = iface.mapCanvas();
            if (modelData.action === 'locate') {
              if (plugin.positionSource) plugin.positionSource.active = true;
              var settingsItem = iface.findItemByObjectName('positioningSettings');
              if (settingsItem) settingsItem.positioningActivated = true;
              if (plugin.positionSource && plugin.positionSource.valid && main) main.jumpTo(plugin.positionSource.projectedPosition, -1, true);
            } else if (canvas) {
              var point = Qt.point(canvas.width / 2, canvas.height / 2);
              if (modelData.action === 'in') canvas.zoomIn(point); else canvas.zoomOut(point);
            }
          }
        }
      }
    }
  }
  SyncScreen {
    id: syncScreen; anchors.fill: parent; visible: plugin.screen === 'sync'; graphite: plugin.graphite; queue: plugin.fieldQueue; sending: plugin.fieldSending; autoSend: plugin.autoSend; online: plugin.cloudConnection ? plugin.cloudConnection.isReachable : false; safeTop: plugin.safeTop; safeBottom: plugin.safeBottom
    onBackRequested: { plugin.screen = plugin.activeDivision ? 'field' : 'today'; plugin.visible = true; }
    onSendRequested: plugin.uploadPositions()
    onAutoSendToggled: enabled => { plugin.autoSend = enabled; settings.setValue('agritwin/auto_send', enabled ? 'true' : 'false'); }
    onNavigationRequested: destination => plugin.navigateTo(destination)
  }
  MeScreen {
    id: meScreen; anchors.fill: parent; visible: plugin.screen === 'me'; graphite: plugin.graphite; name: String(plugin.fullName || plugin.todayData.worker_name || plugin.todayData.full_name || plugin.username || ''); username: plugin.username; farm: String(plugin.todayData.farm_name || ''); safeTop: plugin.safeTop; safeBottom: plugin.safeBottom
    onToolRequested: tool => plugin.openQfieldTool(tool)
    onSyncRequested: plugin.openSync()
    onAboutRequested: plugin.openQfieldTool('About AgriTwin')
    onSignOutRequested: plugin.signOut()
    onNavigationRequested: destination => plugin.navigateTo(destination)
  }
  Timer { interval: 500; repeat: true; running: plugin.screen === 'today' || plugin.screen === 'map'; onTriggered: plugin.updateDownloadProgress() }
  WebOnlyScreen {
    anchors.fill: parent; visible: plugin.screen === 'web'; graphite: plugin.graphite
    onSignOutRequested: plugin.signOut()
  }
  ToolButton {
    id: todayButton; text: 'AgriTwin'; visible: plugin.token.length > 0
    onClicked: { plugin.screen = 'today'; plugin.loadToday(false); plugin.visible = true; }
  }
  Connections {
    target: cloudProjectsModel
    function onProjectAppended(projectId, hasError) {
      var appendedProject = cloudProjectsModel.findProject(String(projectId));
      if (hasError) {
        if (String(projectId) === plugin.downloadInFlight) plugin.downloadInFlight = '';
        if (String(projectId) === plugin.pendingOpenProject) { plugin.mapDownloadError = 'Could not add field map. Retry when connected.'; plugin.pendingOpenProject = ''; }
        plugin.removeDownloadId(projectId); plugin.downloadNext(); return;
      }
      if (appendedProject && appendedProject.localPath) {
        if (String(projectId) === plugin.pendingOpenProject) {
          var assigned = plugin.divisions.filter(function (row) { return String(row.project) === String(projectId); })[0] || { project: String(projectId), assignment: plugin.selectedAssignment };
          plugin.pendingOpenProject = ''; plugin.downloadInFlight = ''; plugin.openDivision(assigned);
        }
        return;
      }
      if (appendedProject && Number(appendedProject.status) === 2) return;
      if (String(projectId) === plugin.pendingOpenProject || (plugin.downloadIndex > 0 && String(downloadIds[plugin.downloadIndex - 1]) === String(projectId))) {
        plugin.downloadInFlight = String(projectId);
        cloudProjectsModel.projectPackageAndDownload(projectId);
      }
    }
    function onProjectDownloaded(projectId, projectName, projectOwner, hasError, error) {
      if (String(projectId) === plugin.downloadInFlight) plugin.downloadInFlight = '';
      if (String(projectId) === plugin.pendingOpenProject) {
        if (hasError) { plugin.mapDownloadError = String(error || 'Download failed. Retry when connected.'); plugin.pendingOpenProject = ''; plugin.removeDownloadId(projectId); }
        else { plugin.pendingOpenProject = ''; var d = plugin.divisions.filter(function (x) { return String(x.project) === String(projectId); })[0] || { project: String(projectId), assignment: plugin.selectedAssignment }; plugin.openDivision(d); }
      } else if (hasError) plugin.removeDownloadId(projectId);
      plugin.downloadNext();
    }
    function onPushFinished(projectId, isDownloadingProject, hasError, error) {
      if (plugin.signOutAfterSync && !hasError) { plugin.signOutAfterSync = false; plugin.finishSignOut(); }
    }
  }
  Connections {
    target: iface.findItemByObjectName('overlayFeatureFormDrawer') ? iface.findItemByObjectName('overlayFeatureFormDrawer').featureForm : null
    function onSaved() { plugin.onFieldFormSaved(); }
  }
  Connections {
    target: cloudConnection
    function onLoginFailed(reason) { plugin.onCloudLoginFailed(reason); }
    function onIsReachableChanged() { if (cloudConnection.isReachable) { plugin.ensureCloudSession(true); plugin.beginDownloads(); } }
    function onStatusChanged() {
      if (cloudConnection.status === QfCloudConnection.Connecting) { plugin.cloudLoginAttemptInFlight = true; cloudLoginTimeout.restart(); return; }
      if (cloudConnection.status !== QfCloudConnection.LoggedIn) return;
      cloudLoginTimeout.stop(); plugin.cloudLoginAttemptInFlight = false; plugin.cloudLoginBackoff = 3000; plugin.cloudLoginError = ''; plugin.cloudNeedsSignIn = false;
      plugin.beginDownloads();
      if (plugin.pendingOpenProject) {
        plugin.mapDownloadError = '';
        var pending = String(plugin.pendingOpenProject), project = cloudProjectsModel ? cloudProjectsModel.findProject(pending) : null;
        if (plugin.downloadInFlight !== pending && !(project && Number(project.status) === 2)) { plugin.downloadInFlight = pending; if (!project) cloudProjectsModel.appendProject(pending); else cloudProjectsModel.projectPackageAndDownload(pending); }
      }
    }
  }
  Connections {
    target: Qt.application
    function onStateChanged() { if (Qt.application.state === Qt.ApplicationActive) plugin.onApplicationResumed(); }
  }
  Connections {
    target: cloudProjectsModel
    function onCurrentProjectIdChanged() { if (plugin.overlayProjectId && String(cloudProjectsModel.currentProjectId || '') !== plugin.overlayProjectId) plugin.clearFieldLayers(); }
  }
  Connections {
    target: iface
    function onLoadProjectEnded(path, name) { plugin.ensureDivisionOverlay(); plugin.updateFieldLayers(); }
  }
  Connections {
    target: qgisProject
    function onIsDirtyChanged(dirty) { if (!plugin.changingTemporaryLayers) plugin.projectDirtyBeforeOverlay = dirty; }
    function onFileNameChanged() { plugin.projectDirtyBeforeOverlay = false; plugin.clearFieldLayers(); }
  }
  Dialog {
    id: pendingDialog
    property string message: ''
    width: Math.min(plugin.width - plugin.metrics.screenMargin * 2, 360)
    title: 'Pending changes';
    standardButtons: Dialog.Yes | Dialog.No
    onAccepted: {
      if (cloudProjectsModel && cloudProjectsModel.currentProjectId) {
        plugin.signOutAfterSync = true;
        cloudProjectsModel.projectPush(cloudProjectsModel.currentProjectId, true);
      } else plugin.finishSignOut();
    }
    onRejected: plugin.finishSignOut()
    contentItem: Text { text: pendingDialog.message; wrapMode: Text.Wrap; color: graphite.ink; padding: plugin.metrics.cardPadding; width: pendingDialog.width - plugin.metrics.cardPadding * 2 }
  }
}
