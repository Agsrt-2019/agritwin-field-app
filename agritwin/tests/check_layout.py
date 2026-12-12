"""Render adversarial AgriTwin screen states and check their visible item bounds."""
import os
import sys
import time
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
from PySide6.QtCore import QObject, QUrl
from PySide6.QtGui import QFont, QFontMetricsF, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent, QQmlExpression
from PySide6.QtQuick import QQuickItem, QQuickWindow

output = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/agritwin-layout-shots")
output.mkdir(parents=True, exist_ok=True)
app = QGuiApplication(sys.argv[:1])
engine = QQmlApplicationEngine()
engine.addImportPath(str(Path(__file__).parent / "qml_stubs"))
rootdir = Path(__file__).parents[1] / "plugins/agritwin_home"
engine.rootContext().setContextProperty("agritwinBuild", True)
graphite = QQmlComponent(engine, QUrl.fromLocalFile(str(rootdir / "Graphite.qml"))).create()
warnings = []
engine.warnings.connect(lambda values: warnings.extend(value.toString() for value in values))

long_name = "Extremely long assigned plant disease verification form name "
forms = [f"{long_name}{n:02d}" for n in range(10)]
division_name = "North eastern demonstration division with a sixty character label"
farm_name = "An unusually long demonstration farm name for the assigned field"
worker_name = "Field worker with a deliberately long name used for layout review"
feature = {
    "type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[77, 12], [77.001, 12], [77.001, 12.001], [77, 12.001], [77, 12]]]},
    "properties": {"division_id": division_name, "assignment": "assignment-123456789", "label": division_name,
                   "plants": [{"id": f"PLANT-{n:04d}", "lat": 12, "lon": 77, "r": 8} for n in range(12)], "form_layers": ["layer"]},
}
divisions = [{"title": division_name, "subtitle": farm_name, "badge": "In progress", "forms": forms,
              "due_label": "Due after the next field review", "project": "project-1", "done_count": 12, "total_count": 1234}
             for _ in range(6)]
queue = [{"lat": 12.34567 + n / 100000, "lon": 76.54321, "record": "Field record"} for n in range(10)]
plants = [{"id": f"PLANT-{n:04d}", "distance_m": n * 3, "radius_m": 8, "bearing": n * 31, "last_checked": "12 December 2026"} for n in range(10)]
position = QObject()
cases = {
    "signin": ("SignInScreen.qml", {"initialUsername": worker_name, "errorText": "A very long connection error that should wrap within the sign in card and remain readable."}),
    "today": ("TodayScreen.qml", {"divisions": divisions, "workerName": worker_name, "queueCount": 1234, "plantsToday": 1234, "active": divisions[0]}),
    "map": ("DivisionMapScreen.qml", {"selected": feature, "divisions": [feature], "ready": False, "statusText": "Cached work details need a connection before recording can continue", "plants": plants, "formLayers": [{"id": "layer", "name": forms[0]}], "positionRows": [], "currentFix": {"lat": 12, "lon": 77}, "doneCount": 12, "totalCount": 1234}),
    "picker": ("PlantPicker.qml", {"plants": plants, "chosen": plants[-1], "gateOpen": False, "reasonShown": True, "formLayers": [{"id": "layer", "name": forms[0]}], "currentFix": {"lat": 12, "lon": 77}}),
    "sync": ("SyncScreen.qml", {"queue": queue, "online": False, "sending": True}),
    "sent_back": ("SentBackScreen.qml", {"records": [{"form": forms[n], "plant_id": f"PLANT-{n:04d}", "reason": "Please review this field observation. " * 3, "recorded_at": "12 December 2026"} for n in range(10)], "message": "A long sync message that must wrap without leaving the screen."}),
    "me": ("MeScreen.qml", {"name": worker_name, "username": "worker.with.a.long.account.name@example.invalid", "farm": farm_name}),
    "web": ("WebOnlyScreen.qml", {}),
    "bottom_nav": ("BottomNav.qml", {"current": "today", "light": True}),
    "sync_chip": ("SyncChip.qml", {"waiting": 1234, "sending": True}),
    "tools": ("ToolGroup.qml", {"groupTitle": "TOOLS AND FIELD SETTINGS", "items": ["GPS & position details", "Layers & legend", "Measure", "Navigate to a point", "Bookmarks", "Tracking", "Snapping & drawing aids", "Search", "Settings", "Message log"]}),
    "signin_clean": ("SignInScreen.qml", {"initialUsername": "field.worker"}),
    "today_loading": ("TodayScreen.qml", {"loading": True, "divisions": [], "workerName": worker_name}),
    "today_empty": ("TodayScreen.qml", {"divisions": [], "workerName": worker_name, "queueCount": 0, "plantsToday": 0}),
    "today_error": ("TodayScreen.qml", {"divisions": [], "workerName": worker_name, "errorText": "A long assignment refresh error that must wrap inside the available screen width."}),
    "map_ready": ("DivisionMapScreen.qml", {"selected": feature, "divisions": [feature], "ready": True, "statusText": "Ready to record", "plants": plants, "positionRows": [], "currentFix": {"lat": 12, "lon": 77}, "doneCount": 12, "totalCount": 1234}),
    "picker_empty": ("PlantPicker.qml", {"plants": [], "chosen": None, "gateOpen": False, "formLayers": []}),
    "sync_ready": ("SyncScreen.qml", {"queue": [], "online": True, "sending": False}),
    "sent_back_empty": ("SentBackScreen.qml", {"records": [], "message": "No records have been returned."}),
}
sizes = [(320, 640), (360, 740), (412, 915)]
failures = []
reported_overlaps = set()

def descendants(item):
    stack = [item]
    while stack:
        current = stack.pop()
        yield current
        if isinstance(current, QQuickItem):
            stack.extend(current.childItems())

def scale_text(item, scale):
    for node in descendants(item):
        if "QQuickText" in node.metaObject().className():
            font = node.property("font")
            if isinstance(font, QFont) and font.pixelSize() > 0:
                font.setPixelSize(round(font.pixelSize() * scale))
                node.setProperty("font", font)

def inspect(name, item, window, width, height, scale):
    for node in descendants(item):
        if not isinstance(node, QQuickItem) or not node.isVisible() or node.width() <= 0 or node.height() <= 0:
            continue
        point = node.mapToItem(item, 0, 0)
        right, bottom = point.x() + node.width(), point.y() + node.height()
        parent = node.parentItem()
        in_scroll = False
        while parent is not None and parent is not item:
            if "Flickable" in parent.metaObject().className() or "ListView" in parent.metaObject().className():
                in_scroll = True
                break
            parent = parent.parentItem()
        if not in_scroll and (point.x() < -1 or point.y() < -1 or right > width + 1 or bottom > height + 1):
            failures.append(f"{name} {width}x{height} scale {scale}: visible item outside screen ({node.metaObject().className()})")
        if "QQuickText" in node.metaObject().className():
            painted_width = float(node.property("paintedWidth") or 0)
            painted_height = float(node.property("paintedHeight") or 0)
            unclipped = QQmlExpression(engine.rootContext(), node, "elide === Text.ElideNone && wrapMode === Text.NoWrap").evaluate()[0]
            if unclipped and (painted_width > node.width() + 2 or painted_height > node.height() + 2):
                failures.append(f"{name} {width}x{height} scale {scale}: Text is clipped without elide")
        class_name = node.metaObject().className()
        if "QQuickColumn" in class_name or "QQuickRow" in class_name or "QQuickFlow" in class_name:
            siblings = [child for child in node.childItems() if child.isVisible() and child.width() > 0 and child.height() > 0]
            for index, first in enumerate(siblings):
                first_point = first.mapToItem(node, 0, 0)
                for second in siblings[index + 1:]:
                    second_point = second.mapToItem(node, 0, 0)
                    overlap_x = min(first_point.x() + first.width(), second_point.x() + second.width()) - max(first_point.x(), second_point.x())
                    overlap_y = min(first_point.y() + first.height(), second_point.y() + second.height()) - max(first_point.y(), second_point.y())
                    if overlap_x > 1 and overlap_y > 1:
                        key = (name, width, height, scale, class_name, node.objectName())
                        if key not in reported_overlaps:
                            reported_overlaps.add(key)
                            failures.append(f"{name} {width}x{height} scale {scale}: visible {class_name} siblings overlap in {node.objectName()!r}: {first.metaObject().className()}({first_point.x():.1f},{first_point.y():.1f},{first.width():.1f},{first.height():.1f}) / {second.metaObject().className()}({second_point.x():.1f},{second_point.y():.1f},{second.width():.1f},{second.height():.1f})")
                        break
    if name == "today":
        cards = [node for node in descendants(item) if isinstance(node, QQuickItem) and node.objectName() == "divisionCard" and node.isVisible()]
        for card in cards:
            card_pos = card.mapToItem(item, 0, 0)
            for node in descendants(card):
                if node is card or not isinstance(node, QQuickItem) or not node.isVisible() or node.width() <= 0 or node.height() <= 0:
                    continue
                pos = node.mapToItem(item, 0, 0)
                if pos.x() < card_pos.x() - 1 or pos.y() < card_pos.y() - 1 or pos.x() + node.width() > card_pos.x() + card.width() + 1 or pos.y() + node.height() > card_pos.y() + card.height() + 1:
                    failures.append(f"{name}: visible child extends beyond its division card")
        for flow in [node for node in descendants(item) if isinstance(node, QQuickItem) and node.objectName() == "divisionFormChips" and node.isVisible()]:
            visible_chips = [node for node in descendants(flow) if isinstance(node, QQuickItem) and node.objectName() == "formChip" and node.isVisible()]
            if len(visible_chips) > 3 or flow.width() > flow.parentItem().width() + 1:
                failures.append(f"{name}: form chips exceed their card or overflow count ({len(visible_chips)}, {flow.width():.1f}/{flow.parentItem().width():.1f})")
        scrolls = [node for node in descendants(item) if isinstance(node, QQuickItem) and "Flickable" in node.metaObject().className()]
        navs = [node for node in descendants(item) if isinstance(node, QQuickItem) and node.objectName() == "bottomNav" and node.isVisible()]
        for scroll in scrolls:
            for nav in navs:
                if scroll.property("contentHeight") < scroll.height() + nav.height() - 1:
                    failures.append(f"{name}: scroll range does not clear the bottom navigation")

for name, (filename, props) in cases.items():
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(rootdir / filename)))
    if component.isError():
        failures.extend(f"{name}: {error.toString()}" for error in component.errors())
        continue
    for width, height in sizes:
        for scale in (1.0, 1.3):
            window = QQuickWindow(); window.resize(width, height); window.setColor("#111416")
            initial = {"graphite": graphite, "visible": True, "width": width, "height": height, "safeTop": 24, "safeBottom": 24, **props}
            item = component.createWithInitialProperties(initial, engine.rootContext())
            if item is None:
                failures.extend(f"{name}: {error.toString()}" for error in component.errors()); window.close(); continue
            item.setParentItem(window.contentItem()); window.show()
            for _ in range(4): app.processEvents(); time.sleep(.01)
            scale_text(item, scale); app.processEvents()
            image = window.grabWindow()
            path = output / f"{name}_{width}x{height}_font{scale:.1f}.png"
            if not image.save(str(path)): failures.append(f"Could not render {path.name}")
            inspect(name, item, window, width, height, scale)
            item.deleteLater(); window.close(); app.processEvents()

# Recreate the prior unbounded single-row layout with the same long labels.
font_metrics = QFontMetricsF(QFont("Google Sans Flex", 10))
legacy_width = sum(font_metrics.horizontalAdvance(value) + 16 for value in forms)
if legacy_width <= 320 - 40 - 40:
    failures.append("Legacy chip overflow case was not strong enough to reproduce the prior defect")
else:
    print("legacy chip overflow reproduced by adversarial form names")

for warning in warnings:
    if "agritwin_home" in warning:
        failures.append("QML warning: " + warning)
for failure in failures:
    print("LAYOUT CHECK FAILED:", failure)
print(f"Rendered {len(cases) * len(sizes) * 2} screen images to {output}")
sys.exit(1 if failures else 0)
