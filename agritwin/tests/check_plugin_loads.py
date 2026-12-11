"""Load the bundled AgriTwin home plugin with Qt 6 and stand-ins for QField objects; fail on any load error."""
import sys, os
from PySide6.QtCore import QObject, Slot, QUrl, QTimer, QSettings, QCoreApplication, QEvent
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent
from PySide6.QtQuick import QQuickItem
app = QGuiApplication(sys.argv)
eng = QQmlApplicationEngine(); eng.addImportPath(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'qml_stubs'))
eng.loadData(b'import QtQuick\nimport QtQuick.Window\nWindow { width: 412; height: 892; visible: false; Item { objectName: "welcomeScreen"; anchors.fill: parent } Item { objectName: "positionSource"; property var positionInformation: null; property bool active: false } }')
win = eng.rootObjects()[0]
class Settings(QObject):
    @Slot(str, 'QVariant', result='QVariant')
    def value(self, k, d=None): return d
    @Slot(str, 'QVariant')
    def setValue(self, k, v): pass
    @Slot(str)
    def remove(self, k): pass
class Iface(QObject):
    @Slot(result=QObject)
    def mainWindow(self): return win
    @Slot(str, result=QObject)
    def findItemByObjectName(self, n):
        return win.findChild(QObject, n)
    @Slot(QObject)
    def addItemToPluginsToolbar(self, i): pass
    @Slot(result=QObject)
    def mapCanvas(self): return None
    @Slot(str)
    def loadFile(self, p): pass
iface, settings = Iface(), Settings()
ctx = eng.rootContext(); ctx.setContextProperty('iface', iface); ctx.setContextProperty('settings', settings); ctx.setContextProperty('qgisProject', None); ctx.setContextProperty('agritwinBuild', True)
warnings = []
eng.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
plugin_dir = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'plugins', 'agritwin_home'))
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
if obj:
    print('parent is window contentItem:', obj.parentItem() is not None, 'visible', obj.property('visible'), 'screen', obj_screen)
    w = win.findChild(QObject, 'welcomeScreen'); w_visible = w.property('visible'); print('welcome visible after load:', w_visible)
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
    initial = {'graphite': graphite, 'visible': False, 'width': 412, 'height': 892}
    initial.update(stub_data)
    screen = component.createWithInitialProperties(initial, ctx)
    if not screen:
        screen_failures.append(filename + ': ' + '; '.join(e.toString() for e in component.errors()))
        continue
    screen.setParentItem(win.contentItem())
    print('screen-created:', filename)
    loaded_screens.append(screen)
def cleanup():
    for screen in loaded_screens:
        try: screen.deleteLater()
        except RuntimeError: pass
    if obj:
        try: obj.deleteLater()
        except RuntimeError: pass
    QCoreApplication.sendPostedEvents(None, QEvent.DeferredDelete)
    QTimer.singleShot(0, app.quit)
QTimer.singleShot(1200, cleanup); app.exec()
bad = [w for w in warnings if 'Binding loop' not in w and 'local file is disabled' not in w]
for w in bad: print('QML WARNING:', w)
ok = obj_created and obj_screen == 'signin' and not w_visible and not screen_failures and not bad
for failure in screen_failures: print('SCREEN LOAD ERROR:', failure)
print('plugin-load-ok' if ok else 'PLUGIN LOAD FAILED')
sys.exit(0 if ok else 1)
