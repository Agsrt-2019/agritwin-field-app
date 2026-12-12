"""Load the bundled AgriTwin home plugin with Qt 6 and stand-ins for QField objects; fail on any load error."""
import sys, os
os.environ.setdefault('QML_XHR_ALLOW_FILE_READ', '1')
from enum import Enum
from PySide6.QtCore import QObject, Slot, Signal, Property, QUrl, QTimer, QSettings, QCoreApplication, QEvent, Qt, QEnum
from PySide6.QtGui import QGuiApplication, QKeyEvent
from PySide6 import QtQml
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent
from PySide6.QtQuick import QQuickItem
app = QGuiApplication(sys.argv)
eng = QQmlApplicationEngine(); eng.addImportPath(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'qml_stubs'))
eng.loadData(b'import QtQuick\nimport QtQuick.Window\nWindow { width: 412; height: 892; visible: false; Item { objectName: "welcomeScreen"; anchors.fill: parent } Item { objectName: "positionSource"; property var positionInformation: null; property bool active: false } Item { objectName: "positioningSettings"; property bool positioningActivated: false } }')
win = eng.rootObjects()[0]
class Settings(QObject):
    def __init__(self): super().__init__(); self.values = {}
    @Slot(str, 'QVariant', result='QVariant')
    def value(self, k, d=None): return self.values.get(k, d)
    @Slot(str, 'QVariant')
    def setValue(self, k, v): self.values[k] = v
    @Slot(str)
    def remove(self, k): self.values.pop(k, None)
class CloudProject(QObject):
    def __init__(self): super().__init__(); self._local_path = '/local/field-package.qgs'; self.status_value = 0
    localPathChanged = Signal()
    statusChanged = Signal()
    def setLocalPath(self, value): self._local_path = value; self.localPathChanged.emit()
    def setStatus(self, value): self.status_value = value; self.statusChanged.emit()
    localPath = Property(str, lambda self: self._local_path, setLocalPath, notify=localPathChanged)
    name = Property(str, lambda self: 'Field package')
    status = Property(int, lambda self: self.status_value, setStatus, notify=statusChanged)
class CloudProjects(QObject):
    currentProjectIdChanged = Signal()
    isRefreshingChanged = Signal()
    projectAppended = Signal(str, bool, 'QVariant')
    projectDownloaded = Signal(str, str, str, bool, 'QVariant')
    pushFinished = Signal(str, bool, bool, 'QVariant')
    isRefreshing = Property(bool, lambda self: False, notify=isRefreshingChanged)
    def getCurrentProjectId(self): return self._current_project_id
    @Slot(str)
    def setCurrentProjectId(self, value): self._current_project_id = str(value); self.currentProjectIdChanged.emit()
    currentProjectId = Property(str, getCurrentProjectId, setCurrentProjectId, notify=currentProjectIdChanged)
    packageCount = Property(int, lambda self: self.package_count)
    def __init__(self): super().__init__(); self.appended = []; self.package_count = 0; self.async_mode = False; self._current_project_id = 'cb9a5ce9-6538-44ef-b323-d1bae6b06dfa'
    appendCount = Property(int, lambda self: sum(1 for value in self.appended if not value.startswith('download:')))
    @Slot(str, result=QObject)
    def findProject(self, project_id): return project
    @Slot(str)
    def appendProject(self, project_id): self.appended.append(str(project_id)); self.projectAppended.emit(str(project_id), False, None)
    @Slot(str)
    def projectPackageAndDownload(self, project_id):
        self.appended.append('download:' + str(project_id)); self.package_count += 1; project.setStatus(2)
        if self.async_mode: QTimer.singleShot(35, lambda: self._finishDownload(project_id))
    def _finishDownload(self, project_id):
        project.setLocalPath('/local/field-package.qgs'); project.setStatus(0)
        if self._current_project_id != str(project_id): iface.loadFile('/local/field-package.qgs', 'Field package')
        self.setCurrentProjectId(project_id)
        self.projectDownloaded.emit(str(project_id), 'Field package', 'worker', False, None)
    @Slot(str)
    def failDownload(self, project_id): project.setStatus(0); self.projectDownloaded.emit(str(project_id), 'Field package', 'worker', True, 'download failed')
    @Slot(str)
    def setProjectLocalPath(self, path): project.setLocalPath(path)
    @Slot(int)
    def setProjectStatus(self, status): project.setStatus(status)
    @Slot()
    def clearAppended(self): self.appended = []; self.package_count = 0
    @Slot(bool)
    def setAsyncMode(self, value): self.async_mode = value
    @Slot(str)
    def loadCurrentProject(self, project_id): self.setCurrentProjectId(project_id)
class CloudConnection(QObject):
    @QEnum
    class ConnectionStatus(Enum):
        Disconnected = 0
        Connecting = 1
        LoggedIn = 2
    statusChanged = Signal()
    isReachableChanged = Signal()
    loginFailed = Signal(str)
    def __init__(self): super().__init__(); self._status = 0; self._has_token = False; self.login_count = 0; self._username = ''; self._url = ''; self.reachable = True; self.next_failure = ''
    def getStatus(self): return self._status
    def setStatus(self, value): self._status = value; self.statusChanged.emit()
    status = Property(int, getStatus, setStatus, notify=statusChanged)
    def getHasToken(self): return self._has_token
    hasToken = Property(bool, getHasToken)
    loginCount = Property(int, lambda self: self.login_count)
    username = Property(str, lambda self: self._username, lambda self, v: setattr(self, '_username', v))
    url = Property(str, lambda self: self._url, lambda self, v: setattr(self, '_url', v))
    isReachable = Property(bool, lambda self: self.reachable, notify=isReachableChanged)
    @Slot(str)
    @Slot()
    def login(self, password=''):
        self.login_count += 1
        self.setStatus(1)
        def finish():
            if self.next_failure:
                reason = self.next_failure; self.next_failure = ''; self.loginFailed.emit(reason); self.setStatus(0)
            elif self.reachable: self._has_token = True; self.setStatus(2)
            else: self.loginFailed.emit('No connection'); self.setStatus(0)
        QTimer.singleShot(0, finish)
    @Slot(bool)
    def setHasToken(self, value): self._has_token = value
    @Slot(str)
    def setNextFailure(self, value): self.next_failure = value
    @Slot(bool)
    def setReachable(self, value): self.reachable = value; self.isReachableChanged.emit()
    @Slot()
    def logout(self): self.setStatus(0)
    @Slot()
    def cancelLogin(self): self.setStatus(0)
class Project(QObject):
    isDirtyChanged = Signal(bool)
    fileNameChanged = Signal()
    isDirty = Property(bool, lambda self: False, notify=isDirtyChanged)
    fileName = Property(str, lambda self: '/local/field-package.qgs', notify=fileNameChanged)
    @Slot(str, result=QObject)
    def mapLayer(self, layer_id): return None
    @Slot(bool)
    def setDirty(self, dirty): pass
class ProjectUtilsStub(QObject):
    def __init__(self): super().__init__(); self.added = []
    @Slot('QVariant', 'QVariant')
    def addMapLayer(self, project, layer): self.added.append(layer)
    @Slot('QVariant', str)
    def removeMapLayer(self, project, layer_id): pass
    @Slot('QVariant', bool)
    def styleAgriTwinOverlay(self, layer, plants): pass
class CrsUtils(QObject):
    @Slot(result=str)
    def wgs84Crs(self): return 'EPSG:4326'
project = CloudProject()
projects = CloudProjects()
projects.setObjectName('cloudProjectsModel')
projects.setParent(win)
connection = CloudConnection()
connection.setObjectName('cloudConnection')
connection.setParent(win)
project_obj, project_utils, crs_utils = Project(), ProjectUtilsStub(), CrsUtils()
class Iface(QObject):
    loadProjectEnded = Signal(str, str)
    def __init__(self): super().__init__(); self.loaded = []
    loadedCount = Property(int, lambda self: len(self.loaded))
    @Slot(result=QObject)
    def mainWindow(self): return win
    @Slot(str, result=QObject)
    def findItemByObjectName(self, n):
        return win.findChild(QObject, n)
    @Slot(QObject)
    def addItemToPluginsToolbar(self, i): pass
    @Slot(result=QObject)
    def mapCanvas(self): return None
    @Slot(str, str)
    def loadFile(self, p, name): self.loaded.append((p, name))
    @Slot(str, str)
    def finishProjectLoad(self, path, name): self.loadProjectEnded.emit(path, name)
iface, settings = Iface(), Settings()
QtQml.qmlRegisterType(CloudConnection, 'org.qfield.core', 1, 0, 'QfCloudConnection')
QtQml.qmlRegisterModule('org.qfield', 1, 0)
import ctypes, glob, re, subprocess
qtqml_lib = ctypes.CDLL(glob.glob(os.path.dirname(QtQml.__file__) + '/Qt/lib/libQt6Qml.so.6')[0])
register_import = re.search(r'_Z\w*qmlRegisterModuleImportPKc\w*', subprocess.run(['nm', '-D', qtqml_lib._name], capture_output=True, text=True).stdout).group(0)
getattr(qtqml_lib, register_import)(b'org.qfield', -1, b'org.qfield.core', -1, -1)
ctx = eng.rootContext(); ctx.setContextProperty('iface', iface); ctx.setContextProperty('settings', settings); ctx.setContextProperty('qgisProject', project_obj); ctx.setContextProperty('ProjectUtils', project_utils); ctx.setContextProperty('CoordinateReferenceSystemUtils', crs_utils); ctx.setContextProperty('agritwinBuild', True)
warnings = []
eng.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
plugin_dir = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'plugins', 'agritwin_home'))
loader_source = open(os.path.abspath(os.path.join(plugin_dir, '..', '..', '..', 'src', 'app', 'qfpluginmanager.cpp')), encoding='utf-8').read()
legacy_guard = 'property string scopeEndpoint' in loader_source and r'scopeEndpoint.replace(/\\.scope$/' in loader_source and 'if ( isProjectPlugin )' in loader_source
print('legacy field project UI is excluded by the app loader:', legacy_guard)
mobile_qml = open(os.path.abspath(os.path.join(plugin_dir, '..', '..', '..', 'src', 'app', 'qml', 'QgisMobileapp.qml')), encoding='utf-8').read()
map_modes_guarded = all(value in mobile_qml for value in ('property bool agritwinMapMode:', 'property bool agritwinToolsMode:', 'visible: !mainWindow.agritwinMapMode', 'positioningInformationViewEnabled: !mainWindow.agritwinMapMode'))
plugin_source = open(os.path.join(plugin_dir, 'main.qml'), encoding='utf-8').read()
resume_refresh_wired = 'interval: 60000' in plugin_source and 'onApplicationResumed()' in plugin_source and 'ensureCloudSession(true)' in plugin_source
cross_component_timer_safe = 'divisionScreen.sentBackOpen' in plugin_source and 'divisionScreen.sentBack.visible' not in plugin_source
username_casefolded = "String(fieldScope.username || '').toLowerCase() !== cloudUser.toLowerCase()" in plugin_source
guide_guarded = mobile_qml.count('QfGuide {') == mobile_qml.count('visible: !mainWindow.agritwinBuildEnabled') and 'if (!mainWindow.agritwinBuildEnabled) cloudMenuTour.runTour()' in mobile_qml
overlay_style_wired = 'styleAgriTwinOverlay(plantLayer, true)' in plugin_source and 'styleAgriTwinOverlay(boundary, false)' in plugin_source
enum_component = QQmlComponent(eng)
enum_component.setData(b'import QtQuick\nimport org.qfield\nQtObject { property int loggedInValue: QfCloudConnection.LoggedIn }', QUrl())
enum_object = enum_component.create(ctx)
enum_value_ok = bool(enum_object) and enum_object.property('loggedInValue') == 2
print('map/tools:', map_modes_guarded, 'resume refresh:', resume_refresh_wired, 'session username casefold:', username_casefolded, 'timer cross-component state:', cross_component_timer_safe, 'coach-mark guard:', guide_guarded, 'overlay style:', overlay_style_wired, 'registered logged-in value:', enum_value_ok)
main = sys.argv[1] if len(sys.argv) > 1 else os.path.join(plugin_dir, 'main.qml')
comp = QQmlComponent(eng, QUrl.fromLocalFile(os.path.abspath(main)))
if comp.isError():
    for e in comp.errors(): print('LOAD ERROR:', e.toString())
    sys.exit(1)
w_visible = True
obj = comp.create(ctx)
print('created' if obj else 'CREATE FAILED', [e.toString() for e in comp.errors()])
obj_created = bool(obj)
obj_screen = obj.property('screen') if obj else None
def accelerate_active_timers(root_item):
    changed = 0
    stack = [root_item]
    while stack:
        item = stack.pop()
        if item.metaObject().className().endswith('Timer') and item.property('running'):
            item.setProperty('interval', 1)
            changed += 1
        stack.extend(item.children())
    return changed
if obj:
    print('parent is window contentItem:', obj.parentItem() is not None, 'visible', obj.property('visible'), 'screen', obj_screen)
    w = win.findChild(QObject, 'welcomeScreen'); w_visible = w.property('visible'); print('welcome visible after load:', w_visible)
integration_payload = {'updated_at':'2026-12-12T09:00:00Z','divisions':[{'assignment':'ASN-9','division':'SURVEY-R1-DIV01','division_label':'Cluster 1 (B03, 151 plants)','farm':'Test farm','due':None,'status':'Assigned','forms':['disease_verification_agritwin_x'],'qfield_project_id':'cb9a5ce9-6538-44ef-b323-d1bae6b06dfa'}],'projects':['cb9a5ce9-6538-44ef-b323-d1bae6b06dfa']}
if obj:
    harness = QQmlComponent(eng)
    harness.setData(b'import QtQuick\nimport org.qfield\nItem { property var plugin; property string payload; property bool regressionPassed: false; Component.onCompleted: { var data = JSON.parse(payload), id = "cb9a5ce9-6538-44ef-b323-d1bae6b06dfa"; plugin.todayData = data; plugin.divisions = plugin.divisionsWithMetadata(data); var chips = plugin.divisions.length === 1 && plugin.divisions[0].forms.length === 1 && plugin.divisions[0].forms[0] === "Disease verification"; plugin.openDivision(plugin.divisions[0]); plugin.activeDivision = { properties: { assignment: "ASN-9", plants: [] } }; plugin.openMap(); var preservedLoadedProject = plugin.screen === "field" && iface.loadedCount === 0; var locationEnabled = plugin.positionActivationAttempted; var beforeLayers = plugin.divisionLayerIds.length; plugin.fieldProjectId = id; plugin.selectedAssignment = "ASN-9"; plugin.fieldScope = {divisions: [{type:"Feature",geometry:{type:"Polygon",coordinates:[[[77,12],[77.001,12],[77.001,12.001],[77,12]]]},properties:{assignment:"ASN-9",division_id:"D-9",plants:[{id:"P-1",lon:77,lat:12}]}}]}; plugin.cloudProjectsModel.currentProjectId = ""; plugin.ensureDivisionOverlay(); var scopeWaitedForLoad = plugin.divisionLayerIds.length === beforeLayers; plugin.cloudProjectsModel.loadCurrentProject(id); iface.finishProjectLoad("/local/field-package.qgs", "Field package"); var onceCount = plugin.divisionLayerIds.length; plugin.ensureDivisionOverlay(); var scopeDrewOnce = onceCount === 2 && plugin.divisionLayerIds.length === onceCount; plugin.divisions = [{assignment:"S",badge:"Submitted",project:id},{assignment:"A",badge:"To do",project:id},{assignment:"B",badge:"In progress",project:id}]; plugin.selectedAssignment = "B"; plugin.activeDivision = null; plugin.openMap(); var tappedDivisionSelected = plugin.selectedAssignment === "B"; var pillLabels = plugin.fallbackMapPillLabel(false,false) === "No division assigned" && plugin.fallbackMapPillLabel(false,true) === "Preparing map" && plugin.fallbackMapPillLabel(true,true) === "Downloading map"; plugin.cloudProjectsModel.setProjectLocalPath(""); plugin.pendingOpenProject = id; plugin.mapDownloadError = "Waiting for field account sign in."; plugin.cloudConnection.status = QfCloudConnection.LoggedIn; var cloudLoginStarted = !plugin.mapDownloadError && plugin.downloadInFlight === id && plugin.cloudProjectsModel.appendCount === 1; plugin.cloudProjectsModel.failDownload(id); var failureCleared = !plugin.downloadInFlight && !plugin.pendingOpenProject && !!plugin.mapDownloadError; plugin.openDivision({project:id,assignment:"B"}); var retryStarted = plugin.pendingOpenProject === id && plugin.downloadInFlight === id && !plugin.mapDownloadError && plugin.cloudProjectsModel.appendCount === 2; plugin.fieldQueue = [{ lat: 1, lon: 2 }]; plugin.donePlants = { p: true }; plugin.returnedRecords = [{ id: 1 }]; plugin.updatedAt = "old"; plugin.downloadIds = ["old"]; plugin.downloadInFlight = "old"; plugin.pendingOpenProject = "old"; plugin.finishSignOut(); var cleanState = !plugin.todayData.projects && !plugin.downloadIds.length && !plugin.downloadInFlight && !plugin.pendingOpenProject && !plugin.selectedAssignment && !plugin.activeDivision && !plugin.fieldScope && !plugin.fieldProjectId && !plugin.divisionLayerIds.length && !plugin.choiceLayerId && !plugin.permitsLayerId && !plugin.divisions.length && !Object.keys(plugin.donePlants).length && !plugin.returnedRecords.length && !plugin.updatedAt && !plugin.fieldQueue.length; var queuePreserved = JSON.parse(settings.value("agritwin/field_queue/" + id + "/", "[]")).length === 1; plugin.cloudProjectsModel.clearAppended(); plugin.cloudProjectsModel.setProjectLocalPath(""); plugin.cloudConnection.status = QfCloudConnection.LoggedIn; plugin.todayData = { projects: [id] }; plugin.beginDownloads(); var secondWorkerStarted = plugin.cloudProjectsModel.appendCount === 0 && plugin.cloudProjectsModel.findProject(id).status === 2 && plugin.downloadsStarted; regressionPassed = chips && scopeWaitedForLoad && scopeDrewOnce && preservedLoadedProject && locationEnabled && tappedDivisionSelected && pillLabels && cloudLoginStarted && failureCleared && retryStarted && cleanState && queuePreserved && secondWorkerStarted; console.log("plugin regression cases", regressionPassed, chips, scopeWaitedForLoad, scopeDrewOnce, preservedLoadedProject, locationEnabled, tappedDivisionSelected, pillLabels, cloudLoginStarted, failureCleared, retryStarted, cleanState, queuePreserved, secondWorkerStarted); } }', QUrl())
    import json
    runner = harness.createWithInitialProperties({'plugin':obj,'payload':json.dumps(integration_payload)}, ctx)
    QCoreApplication.processEvents()
    integration_ok = bool(runner) and iface.loaded == [] and runner.property('regressionPassed')
    print('already loaded assigned project stayed open without reload:', integration_ok, iface.loaded)
    if runner: runner.deleteLater()
else: integration_ok = False

scenario_harness = QQmlComponent(eng)
scenario_harness.setData(b'''import QtQuick
Item {
  property var plugin
  property var connection
  property var projects
  property bool passed: true
  property int stage: 0
  property int initialLoginCount: 0
  Component.onCompleted: {
    var id = "cb9a5ce9-6538-44ef-b323-d1bae6b06dfa";
    plugin.token = "saved-session"; plugin.username = "worker";
    plugin.todayData = { projects: [id] };
    plugin.divisions = [{ project: id, assignment: "ASN-9", title: "Field" }];
    plugin.pendingOpenProject = id; plugin.selectedAssignment = "ASN-9";
    plugin.downloadIds = []; plugin.downloadInFlight = ""; plugin.downloadIndex = 0;
    plugin.cloudNeedsSignIn = false; plugin.cloudLoginError = ""; plugin.mapDownloadError = "";
    connection.setHasToken(true); connection.setReachable(true); connection.status = 0;
    projects.setAsyncMode(true); projects.setProjectLocalPath(""); projects.setProjectStatus(0);
    projects.setCurrentProjectId(""); projects.clearAppended();
    initialLoginCount = connection.loginCount;
    plugin.ensureCloudSession(); plugin.ensureCloudSession();
    if (connection.loginCount !== initialLoginCount + 1) passed = false;
    stage = 1;
  }
  Timer {
    interval: 10; repeat: true; running: true
    onTriggered: {
      var id = "cb9a5ce9-6538-44ef-b323-d1bae6b06dfa";
      if (stage === 1 && connection.status === 2) {
        plugin.token = ""; plugin.downloadInFlight = ""; plugin.downloadIndex = 0; plugin.downloadsStarted = false;
        plugin.beginDownloads(); stage = 10;
      } else if (stage === 10 && plugin.screen === "field" && projects.packageCount === 1) {
        if (projects.appendCount !== 1 || iface.loadedCount !== 1) passed = false;
        projects.setProjectLocalPath(""); projects.setProjectStatus(2); projects.setCurrentProjectId("");
        plugin.pendingOpenProject = id; plugin.downloadInFlight = ""; projects.clearAppended();
        plugin.beginDownloads();
        if (projects.appendCount !== 0 || projects.packageCount !== 0 || plugin.downloadInFlight !== id) passed = false;
        stage = 2;
      } else if (stage === 2) {
        connection.logout(); connection.setHasToken(false); plugin.cloudNeedsSignIn = false;
        var oldCount = connection.loginCount; plugin.ensureCloudSession(true);
        if (!plugin.cloudNeedsSignIn || connection.loginCount !== oldCount) passed = false;
        connection.setHasToken(true); connection.setNextFailure("Timeout error");
        plugin.cloudNeedsSignIn = false; plugin.ensureCloudSession(true); stage = 3;
      } else if (stage === 3 && connection.status === 0 && plugin.cloudLoginError === "No connection") {
        plugin.cloudLoginError = ""; plugin.mapDownloadError = ""; plugin.ensureCloudSession(true); stage = 4;
      } else if (stage === 4 && connection.status === 2) {
        connection.logout(); connection.setReachable(false); plugin.cloudNeedsSignIn = false;
        oldCount = connection.loginCount; plugin.ensureCloudSession(true);
        if (connection.loginCount !== oldCount) passed = false;
        connection.setReachable(true); stage = 5;
      } else if (stage === 5 && connection.status === 2) {
        projects.setProjectLocalPath(""); projects.setProjectStatus(0); projects.setCurrentProjectId(""); projects.clearAppended();
        plugin.pendingOpenProject = ""; plugin.downloadInFlight = ""; plugin.todayData = { projects: [id] };
        plugin.beginDownloads();
        if (projects.appendCount !== 1 || projects.packageCount !== 1) passed = false;
        stage = 6;
      } else if (stage === 6 && projects.findProject(id).localPath) {
        if (!plugin.downloadsStarted || connection.loginCount < initialLoginCount + 4) passed = false;
        stage = 7; console.log("cloud session, restart, retry, reconnect, and arrived assignment scenarios", passed);
        stop();
      }
    }
  }
}''', QUrl())
scenario_runner = scenario_harness.createWithInitialProperties({'plugin': obj, 'connection': connection, 'projects': projects}, ctx) if obj else None
QCoreApplication.processEvents()
scenario_ok = False
scenario_stage = -1
scenario_debug = ''
if obj:
    obj.setProperty('visible', True); obj.setProperty('screen', 'field'); obj.forceActiveFocus(); QCoreApplication.processEvents()
    print('active plugin QML timers accelerated for warning audit:', accelerate_active_timers(obj))
    QCoreApplication.sendEvent(win, QKeyEvent(QEvent.KeyPress, Qt.Key_Back, Qt.NoModifier)); QCoreApplication.processEvents()
    back_navigation_ok = obj.property('screen') == 'today'
    print('field back returns to today:', back_navigation_ok)
else: back_navigation_ok = False
screen_files = ['SignInScreen.qml', 'TodayScreen.qml', 'DivisionMapScreen.qml', 'PlantPicker.qml', 'SentBackScreen.qml', 'WebOnlyScreen.qml', 'SyncScreen.qml', 'MeScreen.qml', 'BottomNav.qml', 'SyncChip.qml', 'ToolGroup.qml']
screen_failures = []
loaded_screens = []
graphite_component = QQmlComponent(eng, QUrl.fromLocalFile(os.path.join(plugin_dir, 'Graphite.qml')))
graphite = graphite_component.create(ctx)
for filename in screen_files:
    component = QQmlComponent(eng, QUrl.fromLocalFile(os.path.join(plugin_dir, filename)))
    if component.isError():
        screen_failures.append(filename + ': ' + '; '.join(e.toString() for e in component.errors()))
        continue
    stub_data = {
        'TodayScreen.qml': {'divisions': [], 'workerName': 'Worker'},
        'DivisionMapScreen.qml': {'divisions': [], 'plants': [], 'formLayers': [], 'positionPoints': [], 'currentFix': None},
        'PlantPicker.qml': {'plants': [], 'formLayers': [], 'currentFix': None},
        'SyncScreen.qml': {'queue': [], 'online': False},
        'MeScreen.qml': {'name': 'Worker', 'username': 'worker'},
        'SentBackScreen.qml': {'records': []},
        'ToolGroup.qml': {'items': []},
    }.get(filename, {})
    cases = [stub_data]
    if filename == 'DivisionMapScreen.qml':
        cases = [stub_data, {**stub_data, 'positionCollapsed': True}]
    if filename == 'TodayScreen.qml':
        cases = [
            {'divisions': [], 'workerName': 'Worker', 'loading': False, 'errorText': ''},
            {'divisions': [{'title': 'North field', 'subtitle': 'Farm', 'badge': 'Assigned', 'forms': ['Disease verification'], 'due_label': '', 'project': 'project-9', 'done_count': 0, 'total_count': 2}], 'workerName': 'Worker', 'loading': False, 'errorText': ''},
        ]
    for case_index, case_data in enumerate(cases):
        initial = {'graphite': graphite, 'visible': True, 'width': 412, 'height': 892}
        initial.update(case_data)
        screen = component.createWithInitialProperties(initial, ctx)
        if not screen:
            screen_failures.append(filename + ': ' + '; '.join(e.toString() for e in component.errors()))
            continue
        accelerate_active_timers(screen)
        if filename == 'DivisionMapScreen.qml' and case_index == 1:
            screen.setProperty('positionCollapsed', True)
        screen.setParentItem(win.contentItem())
        if filename == 'TodayScreen.qml' and case_index == 1:
            stack = [screen]; objects = []
            while stack:
                item = stack.pop(); objects.append(item); stack.extend(item.childItems() if isinstance(item, QQuickItem) else [])
            chip_row = next((item for item in objects if item.objectName() == 'divisionFormChips'), None)
            chip_repeater = next((item for item in objects if item.objectName() == 'divisionFormChipRepeater'), None)
            chip_present = bool(chip_row and chip_row.property('visible') and chip_repeater and chip_repeater.property('count') == 1)
            print('today assignment form chip present:', chip_present)
            if not chip_present: screen_failures.append('TodayScreen.qml: assignment form chip missing')
        print('screen-created:', filename + (' case ' + str(case_index + 1) if filename in ('TodayScreen.qml', 'DivisionMapScreen.qml') else ''))
        loaded_screens.append(screen)
def cleanup():
    global scenario_ok, scenario_stage, scenario_debug
    if scenario_runner:
        try:
            scenario_stage = scenario_runner.property('stage')
            scenario_ok = scenario_stage == 7 and bool(scenario_runner.property('passed'))
        except RuntimeError: scenario_ok = False
    for screen in loaded_screens:
        try: screen.deleteLater()
        except RuntimeError: pass
    if obj:
        try: obj.deleteLater()
        except RuntimeError: pass
    if scenario_runner:
        try: scenario_runner.deleteLater()
        except RuntimeError: pass
    QCoreApplication.sendPostedEvents(None, QEvent.DeferredDelete)
    QTimer.singleShot(0, app.quit)
QTimer.singleShot(1200, cleanup); app.exec()
print('cloud account session and download scenarios:', scenario_ok, 'stage', scenario_stage)
bad = [w for w in warnings if re.search(r'\b(TypeError|ReferenceError)\b', w, re.IGNORECASE)]
for w in bad: print('QML WARNING:', w)
ok = obj_created and obj_screen == 'signin' and not w_visible and back_navigation_ok and integration_ok and scenario_ok and legacy_guard and map_modes_guarded and resume_refresh_wired and username_casefolded and cross_component_timer_safe and guide_guarded and overlay_style_wired and enum_value_ok and not screen_failures and not bad
for failure in screen_failures: print('SCREEN LOAD ERROR:', failure)
print('plugin-load-ok' if ok else 'PLUGIN LOAD FAILED')
sys.exit(0 if ok else 1)
