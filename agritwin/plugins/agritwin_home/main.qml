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
    if (plugin.isFeatureFormOpen()) {
      if (Qt.inputMethod.visible) Qt.inputMethod.hide();
      else {
        var drawer = iface.findItemByObjectName('overlayFeatureFormDrawer');
        if (drawer && drawer.featureForm) drawer.featureForm.requestCancel();
      }
      event.accepted = true;
      return;
    }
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
  property var newAssignmentKeys: []
  property bool fieldNewWork: false
  property bool fieldJustRecorded: false
  property bool featureFormOpen: false
  property bool formOpening: false
  property bool recordPushSucceeded: false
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
  property var fieldGuide: ({ state: 5, headline: 'Finding your location', line: 'Check that Location is on in your phone, then stand in the open', primary: '', secondary: '', canRecord: false })
  property string fieldStatus: 'Waiting for GPS…'
  property var activeDivision: null
  property var nearbyPlants: []
  property var chosenPlant: null
  property var currentFix: null
  property var bestRecentFix: null
  property var steadyFilterState: null
  property var sharedPlants: ({})
  property string lastReadingKey: ''
  property double lastReadingAt: 0
  property double lastPositionEventAt: 0
  property double locationResumedAt: Date.now()
  property double locationRestartedAt: 0
  property double locationInactiveSince: 0
  property int locationRetryDelay: 30000
  property var fieldQueue: []
  property bool fieldSending: false
  property double fieldSendingSince: 0
  property int sendTicket: 0
  property double finishSince: 0
  property int finishTicket: 0
  property bool fieldOnline: false
  property var donePlants: ({})
  property string lastFixKey: ''
  property var returnedRecords: []
  property string outsideReason: ''
  property string fieldMessage: ''
  property bool finishRequested: false
  property bool finishInFlight: false
  property int lastGuidanceState: 0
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
  Timer { interval: 2000; repeat: true; running: plugin.screen === 'field'; onTriggered: { plugin.evaluateFieldState(); plugin.ensureDivisionOverlay(); plugin.updateFieldLayers(); plugin.clearStrayDestination(); if (!plugin.isFeatureFormOpen() && !Qt.inputMethod.visible && !divisionScreen.pickerOpen && !divisionScreen.sentBackOpen && !divisionScreen.finishConfirmOpen && !plugin.activeFocus) plugin.forceActiveFocus(); } }
  Timer { interval: 3000; repeat: true; running: plugin.screen === 'today' && !!plugin.fieldScope && !!plugin.activeDivision; onTriggered: plugin.evaluateFieldState() }
  Timer { interval: 3000; repeat: true; running: plugin.screen === 'field'; onTriggered: plugin.captureCurrentPosition() }
  Timer {
    interval: 5000; repeat: true
    running: !!plugin.token && Qt.application.state === Qt.ApplicationActive
    onTriggered: plugin.rescueLocation()
  }
  Connections {
    target: plugin.positionSource
    ignoreUnknownSignals: true
    function onPositionInformationChanged() {
      plugin.lastPositionEventAt = Date.now();
      plugin.locationRestartedAt = 0;
      plugin.locationRetryDelay = 30000;
    }
  }
  Connections {
    target: Qt.application
    ignoreUnknownSignals: true
    function onStateChanged() {
      if (Qt.application.state === Qt.ApplicationActive) plugin.locationResumedAt = Date.now();
    }
  }
  Timer { interval: 10000; repeat: true; running: plugin.screen === 'field'; onTriggered: { plugin.persistQueue(); if (plugin.fieldReady) { if (plugin.autoSend) plugin.uploadPositions(); plugin.fetchMyPath(); } else plugin.sendWhereabouts(); plugin.ensureAutoPush(); if (plugin.autoSend && plugin.refreshUnsentRecords() && !plugin.isFeatureFormOpen() && cloudConnection && cloudConnection.isReachable) plugin.pushNow(); if (Date.now() - plugin.fieldScopeCheckedAt > 120000) plugin.loadFieldScope(); } }
  // The map screen counts unsent records as it goes; the other screens must not show an old count (0 after a restart).
  Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: plugin.screen !== 'signin' && plugin.screen !== 'field'; onTriggered: plugin.refreshUnsentRecords() }
  Timer { interval: 30000; repeat: true; running: plugin.screen !== 'signin' && plugin.screen !== 'field'; onTriggered: plugin.sendWaitingRecords() }
  // On a weak signal a request can hang for ever. Give up after 45 s so the worker can try again.
  Timer {
    interval: 3000; repeat: true; running: plugin.fieldSending || plugin.finishInFlight
    onTriggered: {
      if (plugin.fieldSending && Date.now() - plugin.fieldSendingSince > 45000) { plugin.sendTicket++; plugin.fieldSending = false; plugin.fieldOnline = false; }
      if (plugin.finishInFlight && Date.now() - plugin.finishSince > 45000) { plugin.finishTicket++; plugin.finishFailed('No answer. Check your connection and try again.'); }
    }
  }
  Timer { interval: 60000; repeat: true; running: plugin.visible && plugin.screen === 'today'; onTriggered: plugin.loadToday(false) }
  Timer { id: cloudLoginTimeout; interval: 30000; repeat: false; onTriggered: { if (plugin.cloudLoginAttemptInFlight) { plugin.cloudLoginAttemptInFlight = false; plugin.cloudLoginError = 'No connection'; plugin.mapDownloadError = plugin.cloudLoginError; if (plugin.cloudConnection && typeof plugin.cloudConnection.cancelLogin === 'function') plugin.cloudConnection.cancelLogin(); } } }
  // Android's back key reaches the form only while the form has focus, so ask once the panel has slid in.
  Timer {
    id: formFocusTimer; interval: 450; repeat: false
    onTriggered: {
      var drawer = iface.findItemByObjectName('overlayFeatureFormDrawer');
      if (!drawer || !drawer.visible) return;
      drawer.focus = true;
      if (drawer.forceActiveFocus) drawer.forceActiveFocus();
      if (drawer.featureForm) drawer.featureForm.forceActiveFocus();
    }
  }
  Timer { id: guideRefresh; interval: 50; repeat: false; onTriggered: plugin.evaluateFieldState() }
  Timer { interval: 1000; repeat: true; running: plugin.screen === 'field' && !plugin.isFeatureFormOpen(); onTriggered: plugin.evaluateFieldState() }
  Timer { interval: 15000; repeat: true; running: plugin.visible && plugin.screen === 'field' && !plugin.isFeatureFormOpen(); onTriggered: { plugin.pollRecordedPlants(); plugin.retryRecordedPlants(); } }
  Timer { id: formOpenDebounce; interval: 1000; repeat: false; onTriggered: if (!plugin.isFeatureFormOpen()) plugin.formOpening = false }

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
      else { var known = String(settings.value('agritwin/progress/' + (source.assignment || item.assignment), '') || '').split('/'); if (known.length === 2 && Number(known[1]) > 0) { item.done_count = Number(known[0]); item.total_count = Number(known[1]); } }
      if (source.total_count !== undefined) item.total_count = Number(source.total_count);
      else if (source.plants_total !== undefined) item.total_count = Number(source.plants_total);
      else if (source.plant_count !== undefined) item.total_count = Number(source.plant_count);
      if (source.farm || source.farm_name) item.subtitle = String(source.farm || source.farm_name);
      var forms = source.forms || source.form_names || [];
      if (!Array.isArray(forms)) forms = [];
      item.forms = forms.map(function (form) { var name = typeof form === 'string' ? form : String(form.name || form.title || ''); name = name.replace(/_agritwin.*$/i, '').replace(/_/g, ' ').trim().toLowerCase(); return name ? name.replace(/\b\w/g, function (letter) { return letter.toUpperCase(); }) : ''; }).filter(function (name) { return name.length > 0; });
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
    newAssignmentKeys = fresh.map(function (item) { return String(item.assignment || item.key || item.title || '') + '|' + String(item.badge || ''); });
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
      var previousProject = fieldProjectId;
      if (previousProject && previousProject !== id) persistQueue();
      if (previousProject !== id || !activeDivision || String((activeDivision.properties || {}).assignment || '') !== selectedAssignment) resetDivisionChoice();
      if (!isLoaded) {
        clearFieldLayers();
        iface.loadFile(project.localPath, project.name);
      }
      fieldProjectId = id;
      if (previousProject !== id || !fieldQueue.length) {
        try { fieldQueue = JSON.parse(String(settings.value(fieldQueueKey(id), '[]') || '[]')); } catch (e) { fieldQueue = []; }
        lastFixKey = String(settings.value(fieldCursorKey(id), '') || '');
      }
      activeDivision = null;
      try { fieldScope = JSON.parse(String(settings.value(fieldScopeKey(id), '') || settings.value('agritwin/field_scope/' + id, 'null') || 'null')); } catch (e) { fieldScope = null; }
      if (fieldScope && cloudConnection && cloudConnection.username && String(fieldScope.username || '').toLowerCase() !== String(cloudConnection.username).toLowerCase()) fieldScope = null;
      loadPlantsDone(id, null);
      loadSharedPlants(id);
      if (fieldScope) activeDivision = FieldLogic.scopeFeatureForAssignment(fieldScope, selectedAssignment);
      screen = 'field';
      fieldNewWork = newAssignmentKeys.indexOf(String(division.assignment || division.key || '') + '|' + String(division.badge || 'To do')) >= 0 || newAssignmentKeys.some(function (key) { return key.indexOf(String(division.assignment || division.key || '') + '|') === 0; });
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
  function plantsDoneKey(projectId) { return 'agritwin/plants_done/' + projectId + '/' + encodeURIComponent(username); }
  function plantsSharedKey(projectId) { return 'agritwin/plants_shared/' + projectId + '/' + encodeURIComponent(username); }
  function recordedPendingKey(projectId) { return 'agritwin/recorded_pending/' + projectId + '/' + encodeURIComponent(username); }
  function fieldScopeKey(projectId) { return 'agritwin/field_scope/' + projectId + '/' + encodeURIComponent(username); }
  // Recorded trees belong to one worker and one visit, and must survive a restart without internet.
  function loadPlantsDone(projectId, visitKey) {
    var key = plantsDoneKey(projectId);
    if (visitKey !== null && String(settings.value(key + '/visit', '') || '') !== visitKey) {
      settings.setValue(key, '{}'); settings.setValue(key + '/visit', visitKey);
    }
    try { donePlants = JSON.parse(String(settings.value(key, '{}') || '{}')) || ({}); } catch (e) { donePlants = ({}); }
  }
  function loadSharedPlants(projectId) {
    try { sharedPlants = JSON.parse(String(settings.value(plantsSharedKey(projectId), '{}') || '{}')) || ({}); } catch (e) { sharedPlants = ({}); }
  }
  function doneForDivision(divisionId) {
    var result = Object.assign({}, donePlants || {}), shared = sharedPlants[divisionId] || [];
    shared.forEach(function(id) { result[id] = true; });
    return result;
  }
  function pollRecordedPlants() {
    if (!fieldProjectId || !token || !fieldOnline || !cloudConnection || !cloudConnection.isReachable) return;
    var askedFor = fieldProjectId;
    Api.postJson(mobileLive('app_recorded'), { project_id: askedFor }, token, function(status, payload) {
      if (askedFor !== fieldProjectId || status !== 200) return;
      var message = messageOf(payload) || {}, divisionsNow = message.divisions || {};
      sharedPlants = divisionsNow;
      settings.setValue(plantsSharedKey(askedFor), JSON.stringify(sharedPlants));
      (fieldScope && fieldScope.divisions || []).forEach(function(feature) {
        var props = feature.properties || {}, progress = FieldLogic.plantsProgress(feature, doneForDivision(props.division_id));
        var row = divisions.filter(function(entry) { return String(entry.assignment) === String(props.assignment || ''); })[0];
        if (row && progress) { row.done_count = progress.done; row.total_count = progress.total; }
      });
      divisions = divisions.slice();
      evaluateFieldState();
    });
  }
  function retryRecordedPlants() {
    if (!fieldProjectId || !token || !fieldOnline || !cloudConnection || !cloudConnection.isReachable) return;
    var key = recordedPendingKey(fieldProjectId), pending = [];
    try { pending = JSON.parse(String(settings.value(key, '[]') || '[]')) || []; } catch (e) { pending = []; }
    if (!pending.length) return;
    var call = pending[0], askedFor = fieldProjectId;
    Api.postJson(mobileLive('app_plant_recorded'), call, token, function(status) {
      if (askedFor !== fieldProjectId) return;
      if (status !== 417 && status !== 200) return;
      settings.setValue(key, JSON.stringify(FieldLogic.settleRecordedCall(pending, status)));
    });
  }
  function queueRecordedPlant(plant, divisionId) {
    if (!fieldProjectId || !plant) return;
    var key = recordedPendingKey(fieldProjectId), pending = [];
    try { pending = JSON.parse(String(settings.value(key, '[]') || '[]')) || []; } catch (e) { pending = []; }
    pending.push({ project_id: fieldProjectId, division_id: divisionId, plant_id: plant.id, t: Date.now() });
    settings.setValue(key, JSON.stringify(pending));
    retryRecordedPlants();
  }
  // Nothing chosen or typed for one division may carry over to another.
  function resetDivisionChoice() {
    clearRecordedState();
    chosenPlant = null; nearbyPlants = []; outsideReason = ''; finishRequested = false;
    if (divisionScreen) divisionScreen.currentPlants = [];
    fieldReady = false; fieldLeft = false; leaveFixes = 0; leaveSince = 0;
    if (divisionScreen) { divisionScreen.pickerOpen = false; divisionScreen.pickerReasonShown = false; divisionScreen.formListOpen = false; divisionScreen.plantGateOpen = false; }
  }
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
    var askedFor = fieldProjectId, askedBy = username;
    Api.postJson(mobileLive('app_scope'), { project_id: askedFor }, token, function (status, payload, text) {
      if (askedFor !== fieldProjectId || askedBy !== username) return;
      if (status === 417 && String(text || '').indexOf('not open for you') >= 0) {
        // Finished, or taken back by the supervisor: the phone is online and there is nothing left to record here.
        fieldOnline = true; fieldMessage = '';
        if (fieldScope) { fieldScope = Object.assign({}, fieldScope, { divisions: [] }); settings.setValue(fieldScopeKey(askedFor), JSON.stringify(fieldScope)); }
        evaluateFieldState();
        return;
      }
      if (status !== 200) { fieldOnline = false; fieldMessage = 'Offline. Your cached work is ready.'; return; }
      fieldScope = messageOf(payload) || null;
      var cloudUser = cloudConnection ? String(cloudConnection.username || username || '') : String(username || '');
      if (!fieldScope || !cloudUser || String(fieldScope.username || '').toLowerCase() !== cloudUser.toLowerCase()) {
        fieldMessage = 'Sign in to the matching field account to unlock assigned forms.';
        fieldScope = null; fieldScopeFresh = false;
        return;
      }
      fieldScopeFresh = true;
      fieldOnline = true;
      settings.setValue(fieldScopeKey(fieldProjectId), JSON.stringify(fieldScope));
      activeDivision = FieldLogic.scopeFeatureForAssignment(fieldScope, selectedAssignment);
      var visitKey = String(fieldScope && fieldScope.tracks_since || '');
      loadPlantsDone(fieldProjectId, visitKey);
      loadSharedPlants(fieldProjectId);
      (fieldScope.divisions || []).forEach(function (feature) {
        var props = feature.properties || {}, progress = FieldLogic.plantsProgress(feature, doneForDivision(props.division_id));
        if (!progress) return;
        var row = divisions.filter(function (entry) { return String(entry.assignment) === String(props.assignment || ''); })[0];
        if (row) { row.done_count = progress.done; row.total_count = progress.total; settings.setValue('agritwin/progress/' + row.assignment, progress.done + '/' + progress.total); }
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
    var liveValid = !!(locInfo && locInfo.latitudeValid && locInfo.longitudeValid);
    // QField keeps the last position for ever. Trust it only while new readings keep arriving.
    if (liveValid) {
      var readingKey = [locInfo.utcDateTime ? String(locInfo.utcDateTime) : '', locInfo.latitude, locInfo.longitude, locInfo.hacc].join(',');
      if (readingKey !== lastReadingKey) { lastReadingKey = readingKey; lastReadingAt = Date.now(); }
      if (FieldLogic.readingIsStale(lastReadingAt, Date.now())) liveValid = false;
    }
    var liveFix = liveValid ? { valid:true, lat:Number(locInfo.latitude), lon:Number(locInfo.longitude), accuracy:locInfo.haccValid ? Number(locInfo.hacc) : NaN, time:Date.now() } : null;
    if (liveFix) {
      liveFix.speed = locInfo.speedValid ? Number(locInfo.speed) : null;
      liveFix.direction = locInfo.directionValid ? Number(locInfo.direction) : null;
      liveFix.key = readingKey;
      if (!steadyFilterState || readingKey !== steadyFilterState.key) {
        var steady = FieldLogic.steadyPosition(steadyFilterState, liveFix);
        steadyFilterState = steady.state;
        bestRecentFix = { lat: steady.position.lat, lon: steady.position.lon, accuracy: steady.accuracy, time: liveFix.time };
      }
    }
    var locValid = !!bestRecentFix && !FieldLogic.readingIsStale(lastReadingAt, Date.now());
    var loc = locValid ? { lat:Number(bestRecentFix.lat), lon:Number(bestRecentFix.lon) } : null;
    currentFix = loc;
    var pick = FieldLogic.pickDivision(fieldScope.divisions, selectedAssignment, activeDivision, loc);
    if (pick !== activeDivision && !(activeDivision && isFeatureFormOpen())) {
      if (String(((activeDivision || {}).properties || {}).assignment || '') !== String(((pick || {}).properties || {}).assignment || '')) resetDivisionChoice();
      else clearRecordedState();
      activeDivision = pick;
    }
    if (!activeDivision) { fieldReady = false; fieldGuide = FieldLogic.guideState({ hasWork: false, allDone: true }); updateFieldLayers(); return; }
    refreshUnsentRecords();
    var rows = formChoices(); if (JSON.stringify(rows) !== JSON.stringify(formRows)) formRows = rows;
    var edge = loc ? FieldLogic.distanceToDivision(activeDivision, loc.lat, loc.lon) : { d:-1, lat:0, lon:0 };
    var dist = edge.d;
    var rules = Object.assign({}, fieldConfig.readiness_rules || {}, fieldScope.readiness_rules || {}, fieldScope);
    var fixAccuracy = locValid ? Number(bestRecentFix.accuracy) : NaN;
    var readyResult = FieldLogic.evaluateReadiness({ ready:fieldReady, leaveFixes:leaveFixes, leaveSince:leaveSince }, { valid:locValid, accuracy:fixAccuracy, time:Date.now() }, dist, rules);
    fieldReady = readyResult.ready; leaveFixes = readyResult.leaveFixes || 0; leaveSince = readyResult.leaveSince || 0;
    if (readyResult.reasonCode === 'left') fieldLeft = true;
    else if (fieldReady) fieldLeft = false;
    var props = activeDivision.properties || {}, plantsList = props.plants || [];
    var nearbyReachCount = 0;
    if (loc && plantsList.length) {
      var sharedInDivision = sharedPlants[props.division_id] || [];
      var everyPlant = FieldLogic.nearestPlants(plantsList.map(function (p) { return { id:p.id, lat:p.lat, lon:p.lon, r:p.r, last_checked:p.last_checked || p.last_checked_at || '', done:!!p.done || !!donePlants[p.id] || sharedInDivision.indexOf(p.id) >= 0 }; }), loc.lat, loc.lon, plantsList.length).map(function (p) { p.bearing=FieldLogic.bearingDegrees(loc,{lat:p.lat,lon:p.lon}); return p; });
      divisionScreen.currentPlants = everyPlant;
      nearbyReachCount = everyPlant.filter(function (p) { return !p.done && p.distance_m <= p.radius_m; }).length;
      // Always offer trees that still need a record, however many recorded ones are closer.
      nearbyPlants = everyPlant.filter(function (p) { return !p.done; }).slice(0, 6).concat(everyPlant.filter(function (p) { return p.done; }).slice(0, 2)).sort(function (a, b) { return a.distance_m - b.distance_m; });
      if (chosenPlant) { var chosen=plantsList.filter(function(p){return String(p.id)===String(chosenPlant.id);})[0]; if(chosen) { chosenPlant=FieldLogic.nearestPlants([chosen],loc.lat,loc.lon,1)[0]; divisionScreen.plantGateOpen=FieldLogic.plantGate({open:divisionScreen.plantGateOpen,outsideReason:outsideReason},chosenPlant.distance_m,chosenPlant.radius_m,isFeatureFormOpen()).open || !!outsideReason || isFeatureFormOpen(); } }
      if (fieldJustRecorded) {
        var sharedDone = doneForDivision(props.division_id);
        plantsList.forEach(function(p) { if (p.done) sharedDone[p.id] = true; });
        var nextAvailable = FieldLogic.nextPlant(plantsList, chosenPlant && chosenPlant.id, sharedDone, loc.lat, loc.lon);
        recordedNextPlant = nextAvailable ? FieldLogic.nearestPlants([nextAvailable], loc.lat, loc.lon, 1)[0] : null;
      }
    }
    var bearing = loc && dist > 0 ? FieldLogic.compass(loc.lat,loc.lon,edge.lat,edge.lon) : '';
    var todayAssignment = divisions.filter(function (row) { return String(row.assignment || row.key || '') === String(selectedAssignment || props.assignment || ''); })[0];
    var scopeDivisionName = String(props.division_label || props.label || props.division_name || '');
    var divisionName = String(todayAssignment && todayAssignment.title || scopeDivisionName || 'your division').replace(/\s*\([^)]*\)/g,'');
    var sameDivision = divisionScreen.clusterStatus.assignment === String(props.assignment || '');
    divisionScreen.clusterStatus = Object.assign({ assignment:String(props.assignment || '') }, FieldLogic.clusterStatus(sameDivision ? divisionScreen.clusterStatus.zone : '', { fix:locValid, distance:dist, direction:bearing, name:divisionName, nearMeters:rules.near_meters }));
    // The compass marker: the chosen tree, or the division while outside it.
    divisionScreen.compassTarget = !loc ? NaN : chosenPlant ? FieldLogic.bearingDegrees(loc, { lat:Number(chosenPlant.lat), lon:Number(chosenPlant.lon) }) : dist > 0 ? FieldLogic.bearingDegrees(loc, edge) : NaN;
    var openPlants = nearbyPlants.filter(function (p) { return !p.done; });
    fieldGuide = FieldLogic.guideState({ hasWork:true, newWork:fieldNewWork, sentBack:String(props.status || '').toLowerCase() === 'returned', due:props.due_date ? 'Due ' + String(props.due_date) : Math.max(0,plantsList.length-divisionDoneCount())+' plants', finish:finishRequested, remaining:Math.max(0,plantsList.length-divisionDoneCount()), division:divisionName, distance:dist, direction:bearing,
      accuracy:fixAccuracy, maxAccuracy:rules.max_accuracy_meters, nearMeters:rules.near_meters, fix:locValid, locationOff:!positionSource || !positionSource.active,
      arrived:fieldReady, almost:readyResult.reasonCode==='gps_improve', gpsLost:readyResult.reasonCode==='gps_lost', wasReady:fieldReady || readyResult.reasonCode==='gps_lost', left:fieldLeft,
      plants:plantsList.length>0, chosen:!!chosenPlant, tree:chosenPlant ? String(chosenPlant.id).replace(/^[^-]+-/,'') : '', treeNear:!!(chosenPlant && divisionScreen.plantGateOpen), outsideReason:!!outsideReason, otherTreesClose:nearbyReachCount > 1,
      colleagueRecorded:!!(chosenPlant && (sharedPlants[props.division_id] || []).indexOf(chosenPlant.id) >= 0 && !donePlants[chosenPlant.id]),
      treeDistance:chosenPlant ? chosenPlant.distance_m : -1, treeDirection:loc && chosenPlant ? FieldLogic.compass(loc.lat,loc.lon,chosenPlant.lat,chosenPlant.lon) : '',
      nextTree:recordedNextPlant ? String(recordedNextPlant.id).replace(/^[^-]+-/,'')+', '+(recordedNextPlant.distance_m<10?recordedNextPlant.distance_m.toFixed(1):Math.round(recordedNextPlant.distance_m))+' m' : '',
      formOpen:isFeatureFormOpen(), recorded:fieldJustRecorded, offline:isFieldOffline(), sent:recordPushSucceeded && !projectHasPendingChanges(), finishing:finishInFlight, finishBlocked:projectHasPendingChanges(),
      progress:Math.max(0,plantsList.length-divisionDoneCount())+' of '+plantsList.length+' left', nearestTree:openPlants.length ? String(openPlants[0].id).replace(/^[^-]+-/,'')+', '+(openPlants[0].distance_m<10?openPlants[0].distance_m.toFixed(1):Math.round(openPlants[0].distance_m))+' m' : '', nearestTreeName:openPlants.length ? String(openPlants[0].id).replace(/^[^-]+-/,'') : '', nearestTreeNear:openPlants.length ? openPlants[0].distance_m <= openPlants[0].radius_m : false });
    fieldStatus = fieldGuide.headline;
    divisionScreen.plantGateOpen = fieldGuide.canRecord && (!plantsList.length || divisionScreen.plantGateOpen || !!outsideReason);
    updateFieldLayers();
  }
  // Location updates can stop for good without any error; restart them instead of asking the worker to restart the app.
  function rescueLocation() {
    var positioning = iface.findItemByObjectName('positioningSettings');
    if (!token || Qt.application.state !== Qt.ApplicationActive || !positioning || !positioning.positioningActivated || !positionSource) return;
    var lastPositionAt = Math.max(lastPositionEventAt, locationResumedAt);
    var result = FieldLogic.locationRescue({
      active: !!positionSource.active,
      lastEventAt: lastPositionEventAt,
      resumedAt: locationResumedAt,
      lastRestartAt: locationRestartedAt,
      inactiveSince: locationInactiveSince,
      retryDelay: locationRetryDelay
    }, Date.now());
    locationInactiveSince = result.state.inactiveSince;
    locationRestartedAt = result.state.lastRestartAt;
    locationRetryDelay = result.state.retryDelay;
    if (result.action === 'activate') {
      positionSource.active = true;
      console.log('AgriTwin: location restarted after ' + Math.round((Date.now() - lastPositionAt) / 1000) + ' s without a position');
    } else if (result.action === 'reconnect') {
      if (typeof positionSource.triggerDisconnectDevice === 'function') positionSource.triggerDisconnectDevice();
      if (typeof positionSource.triggerConnectDevice === 'function') positionSource.triggerConnectDevice();
      console.log('AgriTwin: location restarted after ' + Math.round((Date.now() - lastPositionAt) / 1000) + ' s without a position');
    }
  }
  function pressMapButton(action) {
    var main = iface.mainWindow(), canvas = iface.mapCanvas();
    if (action === 'locate') {
      if (positionSource) positionSource.active = true;
      var settingsItem = iface.findItemByObjectName('positioningSettings');
      if (settingsItem) settingsItem.positioningActivated = true;
      if (positionSource && positionSource.valid && main) main.jumpTo(positionSource.projectedPosition, -1, true);
    } else if (canvas) {
      var point = Qt.point(canvas.width / 2, canvas.height / 2);
      if (action === 'in') canvas.zoomIn(point); else canvas.zoomOut(point);
    }
  }
  // The worker map has its own guidance, so a destination left in the native map would only draw a second line over it.
  function clearStrayDestination() {
    var navigation = iface.findItemByObjectName('navigation');
    if (navigation && navigation.isActive) navigation.clear();
  }
  // A tree picked in the list or on the map. Being inside the division is enough, also while another tree is out of reach.
  function pickPlant(plant) {
    var name = String(plant.id).replace(/^[^-]+-/, '');
    if (plant.done) fieldMessage = name + ' is already recorded';
    else if (fieldReady && currentFix) { fieldMessage = ''; choosePlant(FieldLogic.nearestPlants([plant], currentFix.lat, currentFix.lon, 1)[0]); }
    else fieldMessage = 'You can choose ' + name + ' when you are in your division';
  }
  function choosePlant(plant) {
    clearRecordedState();
    chosenPlant = plant;
    outsideReason = '';
    divisionScreen.plantGateOpen = FieldLogic.plantGate({ open: false }, plant.distance_m, plant.radius_m, isFeatureFormOpen()).open;
    updateFieldLayers();
    if (isFieldProjectLoaded()) drawDivisionLayers(false);
    showChosenPlant();
    refreshGuideSoon();
  }
  function isFeatureFormOpen() {
    var drawer = iface.findItemByObjectName('overlayFeatureFormDrawer');
    return featureFormOpen || (!!drawer && !!drawer.opened);
  }
  // Records saved on this phone that QFieldCloud has not received yet, over all assigned projects.
  property int unsentRecords: 0
  // Looks at every assigned project: after a restart no project is open, yet its records are still on the phone.
  function projectsWithUnsentRecords() {
    var ids = {}, found = [], current = cloudProjectsModel && cloudProjectsModel.currentProject;
    (todayData.projects || []).forEach(function (value) { var id = typeof value === 'string' ? value : (value.id || value.project_id); if (id) ids[String(id)] = true; });
    if (current && current.id) { delete ids[String(current.id)]; if (Number(current.deltasCount) > 0) found.push(current); }
    Object.keys(ids).forEach(function (id) { try { var project = cloudProjectsModel.findProject(id); if (project && Number(project.deltasCount) > 0) found.push(project); } catch (e) {} });
    return found;
  }
  function refreshUnsentRecords() {
    unsentRecords = projectsWithUnsentRecords().reduce(function (total, project) { return total + Number(project.deltasCount); }, 0);
    return unsentRecords;
  }
  function projectHasPendingChanges() { var project = cloudProjectsModel && cloudProjectsModel.currentProject; return !!project && Number(project.deltasCount) > 0; }
  function sendEverything() { uploadPositions(); pushNow(); }
  function isFieldOffline() { return !fieldOnline || !cloudConnection || !cloudConnection.isReachable; }
  function clearRecordedState() { fieldJustRecorded = false; recordedNextPlant = null; recordPushSucceeded = false; }
  // Creates the point at the tree (or at the worker) and opens QField's own form for it.
  function openNewRecordForm(layer, place, plantId, reason) {
    var drawer = iface.findItemByObjectName('overlayFeatureFormDrawer');
    if (!drawer || !layer || !place) return false;
    try {
      if (typeof drawer.agritwinBuildEnabled !== 'undefined') drawer.agritwinBuildEnabled = typeof agritwinBuild !== 'undefined' && !!agritwinBuild;
      if (typeof drawer.agritwinFormTitle !== 'undefined') drawer.agritwinFormTitle = readableFormName(layer.name);
      if (typeof drawer.agritwinTreeName !== 'undefined') drawer.agritwinTreeName = plantId ? String(plantId) : '';
      var point = GeometryUtils.reprojectPoint(GeometryUtils.point(Number(place.lon), Number(place.lat)), CoordinateReferenceSystemUtils.wgs84Crs(), layer.crs);
      var geometry = GeometryUtils.createGeometryFromWkt('POINT(' + Number(point.x) + ' ' + Number(point.y) + ')');
      drawer.featureModel.feature = FeatureUtils.createBlankFeature(layer.fields, geometry);
      drawer.featureModel.resetAttributes();
      drawer.state = 'Add';
      drawer.closePolicy = Popup.NoAutoClose; // only the tick saves; a tap on the map must not
      drawer.open();
      formFocusTimer.restart();
      return true;
    } catch (e) { console.log('AgriTwin: form could not open: ' + e); return false; }
  }
  function requestPlantForm(plant, reason, layerId) {
    if (formOpening || isFeatureFormOpen()) return;
    if (!activeDivision || !fieldReady) return;
    var plantMode = (activeDivision.properties.plants || []).length > 0;
    if (plantMode && !plant) return;
    if (reason) {
      if (!FieldLogic.outsideReasonAllowed(reason)) return;
      outsideReason = String(reason).trim(); showChosenPlant(); divisionScreen.plantGateOpen = true; updateFieldLayers(); return;
    }
    if (plantMode && !FieldLogic.plantGate({ open: divisionScreen.plantGateOpen, outsideReason: outsideReason }, plant.distance_m, plant.radius_m, isFeatureFormOpen()).allowed) return;
    var layers = activeDivision.properties.form_layers || [];
    var layer = layerId && layers.indexOf(layerId) >= 0 ? qgisProject.mapLayer(layerId) : null;
    if (!layer) { fieldMessage = 'This form is not on this phone yet. Synchronize the map and try again.'; return; }
    // The locks follow a timer: bring them up to date with the gate that was just checked.
    if (layer.readOnly) updateFieldLayers();
    if (layer.readOnly) { fieldMessage = plant ? 'Walk closer to ' + String(plant.id).replace(/^[^-]+-/, '') + ' to record here.' : 'Forms open when you are in your division.'; return; }
    var dashboard = iface.findItemByObjectName('dashBoard');
    if (dashboard) dashboard.activeLayer = layer;
    if (plant && iface.mapCanvas() && iface.mapCanvas().mapSettings) iface.mapCanvas().mapSettings.setCenter(GeometryUtils.reprojectPoint(GeometryUtils.point(plant.lon, plant.lat), CoordinateReferenceSystemUtils.wgs84Crs(), iface.mapCanvas().mapSettings.destinationCrs), true);
    formOpening = true;
    formOpenDebounce.restart();
    var place = plant ? { lat: plant.lat, lon: plant.lon } : currentFix;
    if (!openNewRecordForm(layer, place, plant ? String(plant.id) : '', outsideReason)) { formOpening = false; fieldMessage = 'The form could not be opened. Synchronize the map and try again.'; return; }
    fieldMessage = outsideReason ? 'Outside reason given' : '';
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
      try { if (layer.subsetString !== rule.filter) layer.subsetString = rule.filter; if (layer.readOnly !== !rule.editable) layer.readOnly = !rule.editable; } catch (e) {}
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
      var props = feature.properties || {};
      try {
        if (zoom && !zoomedDivision && String(props.assignment || '') === selectedAssignment) {
          var canvas = iface.mapCanvas();
          if (canvas && canvas.mapSettings) fitMapPoints(canvas.mapSettings, divisionCoordinates(feature), divisionScreen.mapViewportTop, divisionScreen.mapViewportBottom);
          zoomedDivision = true;
        }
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
  function dispatchFieldAction(actionId, formLayerId) {
    var id = String(actionId || '');
    switch (id) {
    case 'refresh': loadToday(false); break;
    case 'start': fieldNewWork = false; if (screen === 'field') evaluateFieldState(); else { var target = divisions.filter(function (d) { return String(d.assignment || d.key || '') === String(selectedAssignment); })[0] || divisions.filter(function (d) { return d.badge === 'To do' || d.badge === 'Sent back'; })[0]; if (target) openDivision(target); else loadToday(false); } break;
    case 'later': screen = 'today'; visible = true; break;
    case 'retry': if (pendingOpenProject) openDivision({project:pendingOpenProject, assignment:selectedAssignment}); else { loadToday(false); beginDownloads(); } break;
    case 'allowLocation': retryPositioning(); break;
    case 'showDivision': fitFieldView(true); break;
    case 'showMe': fitFieldView(false); break;
    case 'directions': openFieldDirections(); break;
    case 'nearestTree': var nearest = nearbyPlants.filter(function (p) { return !p.done; })[0]; if (nearest) choosePlant(nearest); break;
    case 'done': finishDivision(activeDivision); break;
    case 'changeTree': clearRecordedState(); divisionScreen.pickerReasonShown = false; divisionScreen.pickerOpen = true; break;
    case 'cantReach': clearRecordedState(); divisionScreen.pickerReasonShown = true; divisionScreen.pickerOpen = true; break;
    case 'nextTree': advanceToNextTree(); break;
    case 'anotherForm': clearRecordedState(); divisionScreen.formListOpen = true; break;
    case 'finish': clearRecordedState(); finishRequested = true; evaluateFieldState(); break;
    case 'keepWorking': finishRequested = false; evaluateFieldState(); break;
    default: if (id.indexOf('openForm:') === 0) requestPlantForm(chosenPlant, '', id.slice(9));
    }
    refreshGuideSoon();
  }
  // The card must answer a press or a new position at once, not at the next timer tick.
  function refreshGuideSoon() { if (screen === 'field') guideRefresh.start(); }
  function fitFieldView(toDivision) {
    var canvas = iface.mapCanvas(); if (!canvas || !canvas.mapSettings) return;
    var mapSettings = canvas.mapSettings, points = [];
    if (toDivision && activeDivision) points = divisionCoordinates(activeDivision);
    if (currentFix) points.push(GeometryUtils.reprojectPoint(GeometryUtils.point(currentFix.lon,currentFix.lat), CoordinateReferenceSystemUtils.wgs84Crs(),mapSettings.destinationCrs));
    if (chosenPlant && !toDivision) points.push(GeometryUtils.reprojectPoint(GeometryUtils.point(chosenPlant.lon,chosenPlant.lat), CoordinateReferenceSystemUtils.wgs84Crs(),mapSettings.destinationCrs));
    if (points.length > 1 && typeof mapSettings.setExtentFromPoints === 'function') fitMapPoints(mapSettings, points, divisionScreen.mapViewportTop, divisionScreen.mapViewportBottom);
    else if (toDivision && activeDivision && divisionLayerIds.length && typeof LayerUtils.zoomToAgriTwinDivision === 'function') LayerUtils.zoomToAgriTwinDivision(qgisProject.mapLayer(divisionLayerIds[0]), mapSettings, divisionScreen.mapViewportTop, divisionScreen.mapViewportBottom, 24);
    else if (chosenPlant && !toDivision) mapSettings.setCenter(points[points.length-1], true);
    else if (currentFix) mapSettings.setCenter(points[0], true);
  }
  function divisionCoordinates(feature) {
    var geometry = feature && feature.geometry || {}, polygons = geometry.type === 'Polygon' ? [geometry.coordinates] : geometry.type === 'MultiPolygon' ? geometry.coordinates : [], result = [];
    polygons.forEach(function(poly){ (poly || []).forEach(function(ring){ (ring || []).forEach(function(coord){ result.push(GeometryUtils.reprojectPoint(GeometryUtils.point(Number(coord[0]),Number(coord[1])),CoordinateReferenceSystemUtils.wgs84Crs(),iface.mapCanvas().mapSettings.destinationCrs)); }); }); });
    return result;
  }
  // Shows every point inside the free area between the top controls and the card.
  function fitMapPoints(mapSettings, points, top, bottom) {
    var canvas = iface.mapCanvas(), w = Number(canvas && canvas.width), h = Number(canvas && canvas.height);
    if (!points.length || !(w > 0) || !(h > 0)) return;
    var view = FieldLogic.fitExtent(points.map(function (p) { return { x: Number(p.x), y: Number(p.y) }; }), w, h, Number(top), Number(bottom), 84); // clear of the map buttons
    if (!view) return;
    mapSettings.setExtentFromPoints([GeometryUtils.point(view.minX, view.minY), GeometryUtils.point(view.maxX, view.maxY)], 0, false);
  }
  function resetSessionState(clearField) {
    downloadsStarted = false; downloadIds = []; downloadIndex = 0; downloadInFlight = ''; pendingOpenProject = ''; selectedAssignment = ''; activeDivision = null; fieldScope = null; fieldScopeFresh = false; fieldProjectId = ''; divisions = []; todayData = ({}); donePlants = ({}); returnedRecords = []; updatedAt = ''; todayError = ''; todayLoading = false; mapDownloadError = ''; downloadProgress = ({}); chosenPlant = null; nearbyPlants = []; currentFix = null; bestRecentFix = null; fieldReady = false; fieldSending = false; fieldMessage = ''; lastFixKey = ''; outsideReason = ''; lastPositionEntry = ''; finishRequested = false; finishInFlight = false; fieldLeft = false; leaveFixes = 0; leaveSince = 0; fieldNewWork = false; clearRecordedState(); positionActivationAttempted = false;
    fieldQueue = [];
    clearFieldLayers();
  }
  function finishDivision(division) {
    if (!division || !fieldProjectId || finishInFlight) return;
    if (projectHasPendingChanges()) { fieldMessage = 'Send saved records before finishing this division.'; finishRequested = true; evaluateFieldState(); return; }
    finishInFlight = true; finishSince = Date.now();
    var props = division.properties || {}, job = { ticket: ++finishTicket, project: fieldProjectId, worker: username, division: props.division_id, assignment: String(props.assignment || '') };
    sendPositionsThenFinish(job);
  }
  function finishFailed(text) { finishInFlight = false; finishRequested = true; fieldMessage = text; evaluateFieldState(); }
  // The server stops taking positions for a division once it is finished, so the walked path goes first.
  function sendPositionsThenFinish(job) {
    if (job.ticket !== finishTicket || job.project !== fieldProjectId || job.worker !== username) return;
    finishSince = Date.now();
    if (!fieldQueue.length) { submitFinish(job); return; }
    var batch = fieldQueue.slice(0, 500);
    Api.postJson(mobileLive('app_ingest'), { project_id: job.project, points: batch }, token, function (status) {
      if (status === 200) { settlePositions(job.project, job.worker, batch); sendPositionsThenFinish(job); }
      else if (job.ticket === finishTicket) finishFailed('Could not finish this division. Check your connection and try again.');
    });
  }
  function submitFinish(job) {
    Api.postJson(mobileLive('app_finish_division'), { project_id: job.project, division_id: job.division }, token, function (status, payload) {
      if (job.project !== fieldProjectId || job.worker !== username) return;
      if (status === 200) { finishTicket++; finishInFlight = false; divisionFinished(job); }
      else if (job.ticket === finishTicket) finishFailed(status === 417 ? 'This division is no longer open for you. Refresh Today to see your work.' : 'Could not finish this division. Check your connection and try again.');
    });
  }
  function divisionFinished(job) {
    var name = String((divisions.filter(function (row) { return String(row.assignment || row.key || '') === job.assignment; })[0] || {}).title || 'Division').replace(/\s*\([^)]*\)/g, '');
    if (fieldScope) {
      fieldScope = Object.assign({}, fieldScope, { divisions: (fieldScope.divisions || []).filter(function (feature) { return String((feature.properties || {}).assignment || '') !== job.assignment; }) });
      settings.setValue(fieldScopeKey(job.project), JSON.stringify(fieldScope));
    }
    resetDivisionChoice();
    activeDivision = null; selectedAssignment = ''; fieldMessage = '';
    fieldGuide = FieldLogic.guideState({ hasWork: false });
    clearFieldLayers();
    navigateTo('today');
    try { iface.mainWindow().displayToast(name + ' is finished. Thank you.'); } catch (e) {}
  }
  function loadSentBack() {
    if (!fieldProjectId) return;
    Api.postJson(mobileLive('app_sent_back'), { project_id: fieldProjectId }, token, function (status, payload) {
      if (status === 200) { returnedRecords = (messageOf(payload) || {}).records || []; divisionScreen.sentBackMessage = ''; }
      else divisionScreen.sentBackMessage = 'Sent-back records need a connection to refresh.';
    });
  }
  function readableFormName(name) { name = String(name).replace(/_agritwin.*$/i, '').replace(/_/g, ' ').trim(); return name.charAt(0).toUpperCase() + name.slice(1).toLowerCase(); }
  function formChoices() {
    if (!activeDivision || !qgisProject) return [];
    return (activeDivision.properties.form_layers || []).map(function (id) {
      var layer = qgisProject.mapLayer(id);
      return layer ? { id: id, name: readableFormName(layer.name) } : null;
    }).filter(function (row) { return !!row; });
  }
  function openReturnedRecord(record) {
    if (!record || !fieldScope || !qgisProject) return;
    var matchedDivision = (fieldScope.divisions || []).filter(function (division) { return division.properties.division_id === record.division_id; })[0];
    if (matchedDivision) { activeDivision = matchedDivision; clearRecordedState(); }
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
    recordPushSucceeded = false;
    Qt.callLater(function() { pushNow(); });
    if (chosenPlant) {
      fieldJustRecorded = true;
      donePlants[chosenPlant.id] = true;
      queueRecordedPlant(chosenPlant, activeDivision && activeDivision.properties && activeDivision.properties.division_id);
      settings.setValue(plantsDoneKey(fieldProjectId), JSON.stringify(donePlants));
      fieldMessage = isFieldOffline() ? 'Saved on this phone' : 'Sending';
      if (currentFix && activeDivision) {
        var next = FieldLogic.nextPlant(activeDivision.properties.plants || [], chosenPlant.id, doneForDivision(activeDivision.properties.division_id), currentFix.lat, currentFix.lon);
        recordedNextPlant = next ? FieldLogic.nearestPlants([next], currentFix.lat, currentFix.lon, 1)[0] : null;
        outsideReason = '';
      }
      if (isFieldProjectLoaded()) { divisionLayerIds.slice().forEach(function (id) { removeTemporaryLayer(id); }); divisionLayerIds = []; overlayProjectId = ''; ensureDivisionOverlay(); }
    }
    loadSentBack();
  }
  property var recordedNextPlant: null
  property var formRows: []
  function advanceToNextTree() {
    var nextPlant = recordedNextPlant;
    clearRecordedState();
    if (!nextPlant) { fieldMessage = ''; divisionScreen.pickerOpen = true; return; }
    chosenPlant = nextPlant;
    recordedNextPlant = null;
    fieldMessage = '';
    divisionScreen.plantGateOpen = chosenPlant.distance_m <= chosenPlant.radius_m;
    showChosenPlant();
    updateFieldLayers();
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
    try { project.autoPushEnabled = !!(cloudConnection && cloudConnection.isReachable); if (project.autoPushIntervalMins !== 2) project.autoPushIntervalMins=2; } catch (e) {}
  }
  function pushNow() {
    if (!cloudConnection || !cloudConnection.isReachable) return;
    var current = cloudProjectsModel && cloudProjectsModel.currentProject, waiting = projectsWithUnsentRecords();
    if (current && waiting.indexOf(current) < 0) waiting.push(current);
    waiting.forEach(function (project) { try { project.push(false); } catch (e) { console.log('AgriTwin: could not send: ' + e); } });
  }
  function sendWaitingRecords() { if (autoSend && token && !isFeatureFormOpen() && refreshUnsentRecords()) pushNow(); }
  function pointKey(point) { return [point.t, point.lat, point.lon].join(','); }
  // Takes sent points off the queue they came from, even when the worker has opened another map meanwhile.
  function settlePositions(projectId, worker, batch) {
    var sent = ({}); batch.forEach(function (point) { sent[pointKey(point)] = true; });
    function unsent(point) { return !sent[pointKey(point)]; }
    if (projectId === fieldProjectId && worker === username) { fieldQueue = fieldQueue.filter(unsent); persistQueue(); return; }
    var key = 'agritwin/field_queue/' + projectId + '/' + encodeURIComponent(worker), stored = [];
    try { stored = JSON.parse(String(settings.value(key, '[]') || '[]')); } catch (e) { stored = []; }
    settings.setValue(key, JSON.stringify(stored.filter(unsent)));
  }
  function uploadPositions() {
    if (!fieldProjectId || !fieldQueue.length || fieldSending) return;
    var batch = fieldQueue.slice(0, 500), projectId = fieldProjectId, worker = username, ticket = ++sendTicket;
    fieldSending = true; fieldSendingSince = Date.now();
    Api.postJson(mobileLive('app_ingest'), { project_id: projectId, points: batch }, token, function (status, payload) {
      if (ticket === sendTicket) fieldSending = false;
      if (projectId === fieldProjectId && worker === username) fieldOnline = status === 200;
      if (status === 200) settlePositions(projectId, worker, batch); else persistQueue();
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
    var shared = sharedPlants[(activeDivision.properties || {}).division_id] || [];
    return plants.filter(function (p) { return !!p.done || !!done[p.id] || shared.indexOf(p.id) >= 0; }).length;
  }
  function openFieldDirections() {
    if (!activeDivision) return;
    var point = fieldGuide.state === 9 && chosenPlant ? {lat:chosenPlant.lat,lon:chosenPlant.lon} : currentFix ? FieldLogic.distanceToDivision(activeDivision, currentFix.lat, currentFix.lon) : null;
    if (!point || !isFinite(point.lat) || !isFinite(point.lon)) return;
    Qt.openUrlExternally('https://www.google.com/maps/dir/?api=1&travelmode=walking&destination=' + Number(point.lat).toFixed(6) + ',' + Number(point.lon).toFixed(6));
  }
  function isActiveDivision(division) {
    var assignment = String(division && (division.assignment || division.key) || '');
    return !division || (!!activeDivision && String((activeDivision.properties || {}).assignment || '') === assignment);
  }
  function selectTodayDivision(division) {
    if (isActiveDivision(division) && (fieldGuide.state === 6 || fieldGuide.state === 9 || fieldGuide.state === 14)) {
      clearRecordedState(); screen = 'field'; visible = true; activatePositioning('field'); evaluateFieldState();
    } else openDivision(division);
  }
  function navigateTodayDivision(division) {
    if (division && !isActiveDivision(division)) { openDivision(division); return; }
    openFieldDirections();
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
    var pending = refreshUnsentRecords() + fieldQueue.length;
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
    queueCount: plugin.unsentRecords
    plantsToday: Object.keys(plugin.donePlants || {}).length
    active: plugin.divisions.filter(function (d) { return d.badge === 'In progress'; })[0] || plugin.divisions.filter(function (d) { return d.badge !== 'Submitted'; })[0] || null
    onRefreshRequested: plugin.loadToday(false)
    onDivisionSelected: division => plugin.selectTodayDivision(division)
    onNavigateRequested: division => plugin.navigateTodayDivision(division)
    onSignOutRequested: plugin.signOut()
    onSyncRequested: plugin.openSync()
    onNavigationRequested: destination => plugin.navigateTo(destination)
  }
  DivisionMapScreen {
    id: divisionScreen; anchors.fill: parent; visible: plugin.screen === 'field' && !plugin.isFeatureFormOpen(); graphite: plugin.graphite; safeTop: plugin.safeTop; safeBottom: plugin.safeBottom; positionSource: plugin.positionSource; z: 1
    onVisibleChanged: if (visible && !plugin.isFeatureFormOpen() && !Qt.inputMethod.visible) Qt.callLater(function () { if (divisionScreen.visible && !plugin.isFeatureFormOpen() && !Qt.inputMethod.visible) plugin.forceActiveFocus(); })
    divisions: plugin.fieldScope ? plugin.fieldScope.divisions || [] : []; selected: plugin.activeDivision
    ready: plugin.fieldReady; statusText: plugin.fieldStatus; plants: plugin.nearbyPlants; chosenPlant: plugin.chosenPlant
    guidanceDistance: String(plugin.fieldGuide.line || '').split('\n')[0].replace(/^Recording is paused\. /, '')
    guide: plugin.fieldGuide
    onGuideChanged: {
      var state = Number(guide.state || 0);
      if (state !== plugin.lastGuidanceState && [6,8,9,10,12,13,14].indexOf(state) >= 0) Qt.callLater(function(){ plugin.fitFieldView(state === 8 || state === 6 || state === 13 || state === 14); });
      plugin.lastGuidanceState = state;
    }
    onActionRequested: (actionId, layerId) => plugin.dispatchFieldAction(actionId, layerId)
    formLayers: plugin.formRows; returnedRecords: plugin.returnedRecords; fieldMessage: plugin.fieldMessage
    positionPoints: plugin.fieldQueue; mapSettings: iface.mapCanvas() ? iface.mapCanvas().mapSettings : null; currentFix: plugin.currentFix; mapPlants: plugin.activeDivision && plugin.activeDivision.properties.plants ? plugin.activeDivision.properties.plants.map(function(p){var shared=plugin.sharedPlants[(plugin.activeDivision.properties||{}).division_id]||[];return {id:p.id,lat:Number(p.lat),lon:Number(p.lon),radius_m:Number(p.r || p.radius_m || 0),done:!!p.done || !!plugin.donePlants[p.id] || shared.indexOf(p.id)>=0};}) : []; queueLength: plugin.unsentRecords; doneCount: plugin.divisionDoneCount(); totalCount: plugin.activeDivision && plugin.activeDivision.properties.plants ? plugin.activeDivision.properties.plants.length : 0; nearbyCount: plugin.nearbyPlantCount()
    onSyncRequested: plugin.openSync()
    onNavigationRequested: destination => plugin.navigateTo(destination)
    onPlantPickerRequested: {
      if (!plugin.fieldGuide.canRecord) return;
      if (!plugin.chosenPlant) {
        var available = plugin.nearbyPlants.filter(function (p) { return !p.done; });
        if (available.length) plugin.choosePlant(available[0]);
      }
    }
    onPlantSelected: plant => plugin.pickPlant(plant)
    onMarkerTapped: plant => plugin.pickPlant(plant)
    onFormRequested: (plant, reason, layerId) => plugin.requestPlantForm(plant, reason, layerId)
    onDivisionSelected: division => { plugin.clearRecordedState(); plugin.activeDivision = division; plugin.selectedAssignment = String((division.properties || {}).assignment || ''); plugin.resetDivisionChoice(); divisionScreen.plantGateOpen = !(division.properties.plants || []).length; plugin.ensureDivisionOverlay(); plugin.updateFieldLayers(); }
    onFinishRequested: division => plugin.finishDivision(division)
    onDirectionsRequested: plugin.openFieldDirections()
    onNextTreeRequested: plugin.advanceToNextTree()
    onReturnedRecordSelected: record => plugin.openReturnedRecord(record)
    onSentBackRefreshRequested: plugin.loadSentBack()
    onBackRequested: { plugin.screen = 'today'; plugin.visible = true; }
    onRetryPositioningRequested: plugin.retryPositioning()
    onMapButtonPressed: action => plugin.pressMapButton(action)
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
  MapButtons {
    visible: plugin.screen === 'map' && !plugin.isFeatureFormOpen()
    z: 20
    anchors.right: parent.right
    anchors.rightMargin: (iface.mainWindow() ? iface.mainWindow().sceneRightMargin : 0) + plugin.metrics.screenMargin
    anchors.top: parent.top
    anchors.topMargin: plugin.safeTop + 74
    graphite: plugin.graphite
    metrics: plugin.metrics
    onPressed: action => plugin.pressMapButton(action)
  }
  SyncScreen {
    id: syncScreen; anchors.fill: parent; visible: plugin.screen === 'sync'; graphite: plugin.graphite; queue: plugin.fieldQueue; sending: plugin.fieldSending; autoSend: plugin.autoSend; online: plugin.cloudConnection ? plugin.cloudConnection.isReachable : false; safeTop: plugin.safeTop; safeBottom: plugin.safeBottom
    onBackRequested: { plugin.screen = plugin.activeDivision ? 'field' : 'today'; plugin.visible = true; }
    unsentRecords: plugin.unsentRecords; onSendRequested: plugin.sendEverything()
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
    id: todayButton; text: 'AgriTwin'; visible: plugin.token.length > 0 && !plugin.visible // only in the map tools, never behind our own screens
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
      plugin.refreshUnsentRecords();
      if (String(projectId) === String(plugin.fieldProjectId) && !isDownloadingProject && plugin.fieldJustRecorded) {
        Qt.callLater(function () {
          var project = cloudProjectsModel && cloudProjectsModel.currentProject;
          plugin.recordPushSucceeded = !hasError && !!project && !plugin.projectHasPendingChanges();
          if (hasError && (!cloudConnection || !cloudConnection.isReachable)) plugin.fieldOnline = false;
          plugin.fieldMessage = plugin.recordPushSucceeded ? 'Sent' : (hasError && (!cloudConnection || !cloudConnection.isReachable) ? 'Saved on this phone' : hasError ? '' : 'Sending');
          plugin.evaluateFieldState();
        });
      }
      if (plugin.signOutAfterSync && !hasError) Qt.callLater(function () { if (plugin.signOutAfterSync && !plugin.refreshUnsentRecords()) { plugin.signOutAfterSync = false; plugin.finishSignOut(); } });
    }
  }
  Connections {
    target: iface.findItemByObjectName('overlayFeatureFormDrawer') ? iface.findItemByObjectName('overlayFeatureFormDrawer').featureForm : null
    // New records end with confirmed(); saved() is only sent when an existing record is edited.
    function onConfirmed() { plugin.onFieldFormSaved(); }
  }
  Connections {
    target: iface.findItemByObjectName('overlayFeatureFormDrawer')
    ignoreUnknownSignals: true
    function onOpenedChanged() { plugin.featureFormOpen = !!target.opened; if (target.opened) formOpenDebounce.stop(); else plugin.formOpening = false; }
    function onStateChanged() { plugin.featureFormOpen = !!target.opened; if (target.opened) formOpenDebounce.stop(); }
  }
  Connections {
    target: cloudProjectsModel && cloudProjectsModel.currentProject ? cloudProjectsModel.currentProject : null
    ignoreUnknownSignals: true
    function onDeltasCountChanged() { plugin.refreshUnsentRecords(); plugin.evaluateFieldState(); }
  }
  Connections {
    target: cloudConnection
    function onLoginFailed(reason) { plugin.onCloudLoginFailed(reason); }
    function onIsReachableChanged() {
      plugin.ensureAutoPush();
      if (cloudConnection.isReachable) {
        plugin.ensureCloudSession(true); plugin.beginDownloads(); plugin.retryRecordedPlants();
        plugin.sendWaitingRecords();
      }
    }
    function onStatusChanged() {
      if (cloudConnection.status === QfCloudConnection.Connecting) { plugin.cloudLoginAttemptInFlight = true; cloudLoginTimeout.restart(); return; }
      if (cloudConnection.status !== QfCloudConnection.LoggedIn) return;
      cloudLoginTimeout.stop(); plugin.cloudLoginAttemptInFlight = false; plugin.cloudLoginBackoff = 3000; plugin.cloudLoginError = ''; plugin.cloudNeedsSignIn = false;
      plugin.sendWaitingRecords();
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
      plugin.uploadPositions();
      if (!plugin.refreshUnsentRecords()) { plugin.finishSignOut(); return; }
      plugin.signOutAfterSync = true;
      if (plugin.isFieldOffline()) { try { iface.mainWindow().displayToast('No connection. You will be signed out once your records are sent.'); } catch (e) {} }
      plugin.pushNow();
    }
    onRejected: plugin.finishSignOut()
    contentItem: Text { text: pendingDialog.message; wrapMode: Text.Wrap; color: graphite.ink; padding: plugin.metrics.cardPadding; width: pendingDialog.width - plugin.metrics.cardPadding * 2 }
  }
  // Android draws white status icons: keep something dark behind them on every screen.
  Rectangle { objectName: 'statusBarBacking'; z: 100; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: plugin.safeTop; color: Application.styleHints.colorScheme === Qt.ColorScheme.Light ? plugin.graphite.ivory : plugin.graphite.night } // Android draws dark icons in light mode
}
