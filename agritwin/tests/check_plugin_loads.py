"""Load the bundled AgriTwin home plugin with Qt 6 and stand-ins for QField objects; fail on any load error."""
import sys, os
from PySide6.QtCore import QObject, Slot, QUrl, QTimer, QSettings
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
main = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'plugins', 'agritwin_home', 'main.qml')
comp = QQmlComponent(eng, QUrl.fromLocalFile(os.path.abspath(main)))
if comp.isError():
    for e in comp.errors(): print('LOAD ERROR:', e.toString())
    sys.exit(1)
w_visible = True
obj = comp.create(ctx)
print('created' if obj else 'CREATE FAILED', [e.toString() for e in comp.errors()])
if obj:
    print('parent is window contentItem:', obj.parentItem() is not None, 'visible', obj.property('visible'), 'screen', obj.property('screen'))
    w = win.findChild(QObject, 'welcomeScreen'); w_visible = w.property('visible'); print('welcome visible after load:', w_visible)
QTimer.singleShot(1500, app.quit); app.exec()
bad = [w for w in warnings if 'Binding loop' not in w and 'local file is disabled' not in w]
for w in bad: print('QML WARNING:', w)
ok = bool(obj) and obj.property('screen') == 'signin' and not w_visible
print('plugin-load-ok' if ok else 'PLUGIN LOAD FAILED')
sys.exit(0 if ok else 1)
