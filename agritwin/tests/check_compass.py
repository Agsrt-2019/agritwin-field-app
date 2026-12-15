"""Turns the compass and moves the cluster indicator through its states; optionally saves pictures to a folder."""
import os, sys, time
from pathlib import Path
os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen'); os.environ.setdefault('QT_QUICK_BACKEND', 'software')
from PySide6.QtCore import QObject, Property, Signal, Slot, QUrl, QPointF, Qt
from PySide6.QtGui import QGuiApplication, QColor
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent
from PySide6.QtQuick import QQuickItem, QQuickWindow
from PySide6.QtTest import QTest
shots = Path(sys.argv[1]) if len(sys.argv) > 1 else None
app = QGuiApplication([]); engine = QQmlApplicationEngine(); engine.addImportPath(str(Path(__file__).parent / 'qml_stubs'))
class Settings(QObject):
    @Slot(str, 'QVariant', result='QVariant')
    def value(self, key, default=None): return default
    @Slot(str, 'QVariant')
    def setValue(self, key, value): pass
class Source(QObject):
    changed = Signal()
    def __init__(self): super().__init__(); self.angle = 0.0; self.info = {}
    orientation = Property(float, lambda s: s.angle, notify=changed)
    positionInformation = Property('QVariant', lambda s: s.info, notify=changed)
class MapSettings(QObject):
    changed = Signal()
    def __init__(self): super().__init__(); self.turned = 30.0
    def turn(self, value): self.turned = value; self.changed.emit()
    rotation = Property(float, lambda s: s.turned, turn, notify=changed)
    destinationCrs = Property(str, lambda s: 'EPSG:4326'); mapUnitsPerPixel = Property(float, lambda s: 0.00001)
    @Slot('QVariant', result='QVariant')
    def coordinateToScreen(self, p): return {'x': 180, 'y': 300}
class Crs(QObject):
    @Slot(result=str)
    def wgs84Crs(self): return 'EPSG:4326'
settings, source, ms, crs = Settings(), Source(), MapSettings(), Crs()
for name, value in (('settings', settings),): engine.rootContext().setContextProperty(name, value)
folder = Path(__file__).parents[1] / 'plugins/agritwin_home'
graphite = QQmlComponent(engine, QUrl.fromLocalFile(str(folder / 'Graphite.qml'))).create()
failures = []
def check(label, ok, seen=''):
    print(('PASS ' if ok else 'FAIL ') + label + ('' if ok else f' - saw {seen}'))
    if not ok: failures.append(label)
def run(seconds):
    end = time.time() + seconds
    while time.time() < end: app.processEvents(); time.sleep(0.005)
def walk(item):
    yield item
    for child in item.childItems(): yield from walk(child)
def find(name): return next((i for i in walk(screen) if i.objectName() == name), None)
def box(item): p = item.mapToScene(QPointF(0, 0)); return p.x(), p.y(), p.x() + item.width(), p.y() + item.height()
def apart(a, b): a, b = box(a), box(b); return a[2] <= b[0] + .5 or b[2] <= a[0] + .5 or a[3] <= b[1] + .5 or b[3] <= a[1] + .5
feature = {'type': 'Feature', 'properties': {'assignment': 'A', 'label': 'Cluster 2', 'plants': []}, 'geometry': {'type': 'Polygon', 'coordinates': [[[20, 10], [20.001, 10], [20.001, 10.001], [20, 10]]]}}
forms = [{'id': f'f{i}', 'name': n} for i, n in enumerate(['Crop stress verification', 'Disease verification', 'General field observation', 'Irrigation verification', 'Soil condition verification'])]
states = {'inside': ('Inside Cluster 2', '', '#78d894'), 'near': ('Near Cluster 2', '18 m north-east', '#dfa34d'), 'away': ('Away from Cluster 2', '320 m north-east', '#e16c5b'), 'unknown': ('Finding your location', '', '#a5aaa9')}
for width, height in ((360, 640), (412, 892)):
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(folder / 'DivisionMapScreen.qml')))
    screen = component.createWithInitialProperties({'graphite': graphite, 'selected': feature, 'divisions': [feature], 'ready': True, 'formLayers': forms, 'positionSource': source, 'mapSettings': ms, 'safeTop': 24,
        'guide': {'state': 10, 'headline': 'B01-P0101', 'line': 'Check the tree number. Others are close by.', 'primary': '', 'secondary': 'Change tree', 'secondaryAction': 'changeTree', 'canRecord': True}})
    if screen is None: print(component.errorString()); sys.exit(1)
    window = QQuickWindow(); window.setColor(QColor('#7d8f74')); window.resize(width, height); screen.setParentItem(window.contentItem()); screen.setWidth(width); screen.setHeight(height); window.show(); run(.3)
    size = f'{width}x{height}'; compass, pill = find('compass'), find('clusterIndicator')
    for zone, (title, detail, colour) in states.items():
        screen.setProperty('clusterStatus', {'zone': zone, 'title': title, 'detail': detail}); run(.1)
        seen = (find('clusterTitle').property('text'), find('clusterDetail').property('text'), find('clusterDot').property('color').name())
        check(f'{size} indicator {zone}', seen == (title, detail, colour), seen)
        check(f'{size} {zone} stays clear of the compass', apart(pill, compass), (box(pill), box(compass)))
        if shots: shots.mkdir(parents=True, exist_ok=True); source.angle = 42.0; screen.setProperty('compassTarget', 95.0 if zone != 'inside' else 20.0); run(1.5); window.grabWindow().save(str(shots / f'{size}_{zone}.png'))
    screen.setProperty('clusterStatus', {'zone': 'away', 'title': 'Away from ' + 'Very long cluster name ' * 4, 'detail': '1.2 km north-east'}); run(.1)
    check(f'{size} a long name is cut, not pushed under the compass', apart(pill, compass), (box(pill), box(compass)))
    panel = find('bottomPanel')
    check(f'{size} compass is shown above the panel', compass.isVisible() and box(compass)[3] <= box(panel)[1] - 4, (compass.isVisible(), box(compass), box(panel)))
    check(f'{size} at least two forms are in view', find('fieldFormList').height() >= 112, find('fieldFormList').height())
    if (width, height) == (412, 892):
        def settle(angle): source.angle = float(angle); run(2.2); return compass.property('dialRotation')
        settle(0); check('facing east turns the dial a quarter left', abs(settle(90) + 90) <= 1.5, compass.property('dialRotation'))
        check('and reads 90° E', abs(int(find('compassHeading').property('text').strip('°')) - 90) <= 1 and find('compassName').property('text') == 'E', find('compassHeading').property('text'))
        before = settle(350); source.angle = 10.0; turned = []
        for _ in range(100): run(.02); turned.append(abs(compass.property('dialRotation') - before))
        check('crossing north goes the short way', max(turned) < 22 and min(abs(turned[-1] - 20), 99) <= 2, max(turned))
        screen.setProperty('compassTarget', 120.0); run(.1); check('the green marker sits at its true bearing on the dial', find('compassTarget').isVisible() and find('compassTarget').rotation() == 120)
        screen.setProperty('compassTarget', float('nan')); run(.1); check('no target, no marker', not find('compassTarget').isVisible())
        source.angle = float('nan'); source.info = {'directionValid': True, 'direction': 200.0, 'speedValid': True, 'speed': 1.1}; run(2.5)
        check('without a sensor it uses the walking direction', abs(int(find('compassHeading').property('text').strip('°')) - 200) <= 2, find('compassHeading').property('text'))
        source.info = {'directionValid': True, 'direction': 200.0, 'speedValid': True, 'speed': 0.1}; run(.3)
        check('standing still without a sensor shows no heading', find('compassHeading').property('text') == '–', find('compassHeading').property('text')); source.info = {}
        x1, y1, x2, y2 = box(compass); QTest.mouseClick(window, Qt.LeftButton, Qt.NoModifier, QPointF((x1 + x2) / 2, (y1 + y2) / 2).toPoint()); run(.1)
        check('a tap turns the map back to north', ms.turned == 0, ms.turned)
    window.hide(); screen.setParentItem(None); screen.deleteLater(); run(.1)
print('compass-ok' if not failures else 'COMPASS FAILED'); sys.stdout.flush(); os._exit(1 if failures else 0)
