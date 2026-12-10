import QtQuick
import QtQuick.Controls
import org.qfield
import "logic.js" as Logic
import "api.js" as Api

Item {
  id: plugin
  objectName: 'agritwinHomePlugin'
  anchors.fill: iface.mainWindow().contentItem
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
    if (token) {
      screen = home || 'today';
      if (screen === 'today') loadToday(false);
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
      visible = false;
      iface.loadFile(project.localPath, project.name);
    }
  }

  function signOut() {
    var pending = cloudProjectsModel && cloudProjectsModel.layerObserver && cloudProjectsModel.layerObserver.deltaFileWrapper ? cloudProjectsModel.layerObserver.deltaFileWrapper.count : 0;
    if (pending > 0) {
      pendingDialog.message = 'You have ' + pending + ' records not sent yet. Sync first?';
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

  Rectangle { anchors.fill: parent; color: graphite.night }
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
