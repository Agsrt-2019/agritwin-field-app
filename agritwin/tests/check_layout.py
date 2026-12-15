"""Render adversarial AgriTwin screen states and check their visible item bounds."""
import os
import sys
import time
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
from PySide6.QtCore import QObject, QUrl
from PySide6.QtGui import QFont, QFontDatabase, QFontMetricsF, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent, QQmlExpression
from PySide6.QtQuick import QQuickItem, QQuickWindow

output = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/agritwin-layout-shots")
output.mkdir(parents=True, exist_ok=True)
app = QGuiApplication(sys.argv[:1])
engine = QQmlApplicationEngine()
engine.addImportPath(str(Path(__file__).parent / "qml_stubs"))
rootdir = Path(__file__).parents[1] / "plugins/agritwin_home"
font_path = Path(__file__).parents[1] / "fonts/GoogleSansFlex.ttf"
font_id = QFontDatabase.addApplicationFont(str(font_path))
if font_id < 0 or "Google Sans Flex" not in QFontDatabase.applicationFontFamilies(font_id):
    raise SystemExit(f"Could not load app font: {font_path}")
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
    "today_single": ("TodayScreen.qml", {"divisions": [{"title": "Cluster 2 (B01, 144 plants)", "subtitle": "North Farm", "badge": "In progress", "forms": ["Disease Verification", "Pest Scouting"], "due_label": "Due 31 Dec", "project": "project-1", "done_count": 2, "total_count": 144}], "workerName": "Asha", "queueCount": 0, "plantsToday": 2, "active": {"title": "Cluster 2 (B01, 144 plants)", "forms": ["Disease Verification", "Pest Scouting"], "due_label": "Due 31 Dec", "done_count": 2, "total_count": 144}}),
    "map": ("DivisionMapScreen.qml", {"selected": feature, "divisions": [feature], "ready": False, "statusText": "Cached work details need a connection before recording can continue", "plants": plants, "formLayers": [{"id": "layer", "name": forms[0]}], "positionRows": [], "currentFix": {"lat": 12, "lon": 77}, "doneCount": 12, "totalCount": 1234}),
    "map_forms": ("DivisionMapScreen.qml", {"selected": feature, "divisions": [feature], "ready": True, "statusText": "Ready to record", "guide": {"state": 10, "headline": "B01-P0101", "line": "Choose a form", "primary": "", "secondary": "Change tree", "canRecord": True}, "plants": plants, "formLayers": [{"id": f"layer-{n}", "name": f"Disease verification form {n:02d}"} for n in range(12)], "positionRows": [], "currentFix": {"lat": 12, "lon": 77}, "doneCount": 12, "totalCount": 1234}),
    "map_finish_queued_positions": ("DivisionMapScreen.qml", {"selected": feature, "divisions": [feature], "ready": True, "queueLength": 0, "positionPoints": queue[:3], "guide": {"state": 16, "headline": "Finish division?", "line": "", "primary": "Yes, finish", "primaryAction": "finish", "secondary": "Keep working", "finishBlocked": False, "canRecord": False}, "plants": plants, "formLayers": [], "positionRows": [], "currentFix": {"lat": 12, "lon": 77}, "doneCount": 12, "totalCount": 1234}),
    "picker": ("PlantPicker.qml", {"plants": plants, "chosen": plants[-1], "gateOpen": False, "reasonShown": True, "formLayers": [{"id": "layer", "name": forms[0]}], "currentFix": {"lat": 12, "lon": 77}}),
    "sync": ("SyncScreen.qml", {"queue": queue, "online": False, "sending": True}),
    "sync_records_and_positions": ("SyncScreen.qml", {"queue": queue[:3], "unsentRecords": 1, "online": False, "sending": False}),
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
sizes = [(320, 640), (360, 640), (360, 740), (412, 892)]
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
        # Corners, not origin plus size: parts of the compass dial are turned.
        corners = [node.mapToItem(item, x, y) for x in (0, node.width()) for y in (0, node.height())]
        left, top = min(c.x() for c in corners), min(c.y() for c in corners)
        right, bottom = max(c.x() for c in corners), max(c.y() for c in corners)
        parent = node.parentItem()
        in_scroll = False
        while parent is not None and parent is not item:
            if "Flickable" in parent.metaObject().className() or "ListView" in parent.metaObject().className():
                in_scroll = True
                break
            parent = parent.parentItem()
        if not in_scroll and (left < -1 or top < -1 or right > width + 1 or bottom > height + 1):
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
        for scale in (0.9, 1.0, 1.3):
            window = QQuickWindow(); window.resize(width, height); window.setColor("#111416")
            initial = {"graphite": graphite, "visible": True, "width": width, "height": height, "safeTop": 24, "safeBottom": 24, **props}
            if filename == "SyncChip.qml":
                initial["width"] = 180
                initial["height"] = 48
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
            sync = next((node for node in descendants(item) if isinstance(node, QQuickItem) and node.objectName() == "syncChip" and node.isVisible()), None)
            if sync:
                sync_nodes = list(descendants(sync))
                pill = next((node for node in sync_nodes if isinstance(node, QQuickItem) and node.objectName() == "syncPill" and node.isVisible()), None)
                content = next((node for node in sync_nodes if isinstance(node, QQuickItem) and node.objectName() == "syncContent" and node.isVisible()), None)
                dot = next((node for node in sync_nodes if isinstance(node, QQuickItem) and node.objectName() == "syncDot" and node.isVisible()), None)
                label = next((node for node in sync_nodes if isinstance(node, QQuickItem) and node.objectName() == "syncLabel" and node.isVisible()), None)
                position_pill = next((node for node in descendants(item) if isinstance(node, QQuickItem) and node.objectName() == "positionPill" and node.isVisible()), None)
                if not pill or not content or not dot or not label:
                    failures.append(f"{name} {width}x{height} scale {scale}: sync pill contents are missing")
                else:
                    center = lambda node: (node.mapToItem(item, 0, 0).x() + node.width() / 2, node.mapToItem(item, 0, 0).y() + node.height() / 2)
                    try:
                        pill_center, row_center = center(pill), center(content)
                        for sync_part in (dot, label):
                            if abs(center(sync_part)[1] - pill_center[1]) > 1:
                                failures.append(f"{name} {width}x{height} scale {scale}: sync pill content is not vertically centred within 1dp")
                        if abs(row_center[0] - pill_center[0]) > 1 or abs(row_center[1] - pill_center[1]) > 1:
                            failures.append(f"{name} {width}x{height} scale {scale}: sync pill row is not centred within 1dp")
                        if abs(pill.height() - (44 if position_pill else 36)) > 1 or abs(sync.height() - 48) > 1:
                            failures.append(f"{name} {width}x{height} scale {scale}: sync pill must be 36dp visual (44dp on the map) and 48dp touch height")
                        if position_pill and abs(position_pill.height() - pill.height()) > 1:
                            failures.append(f"{name} {width}x{height} scale {scale}: position and sync pills must share visual height")
                        if position_pill:
                            pos_label = next((node for node in descendants(position_pill) if isinstance(node, QQuickItem) and "QQuickText" in node.metaObject().className() and node.isVisible()), None)
                            if pos_label and abs(center(pos_label)[1] - center(position_pill)[1]) > 1:
                                failures.append(f"{name} {width}x{height} scale {scale}: position pill text is not vertically centred within 1dp")
                    except RuntimeError:
                        failures.append(f"{name} {width}x{height} scale {scale}: sync pill content disappeared during layout")
            if name == "today_single":
                nodes = list(descendants(item))
                cards = [node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == "divisionCard" and node.isVisible()]
                hero = next((node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == "todayHeroCard" and node.isVisible()), None)
                texts = [str(node.property("text") or "") for node in nodes if isinstance(node, QQuickItem) and "QQuickText" in node.metaObject().className() and node.isVisible()]
                if cards or not hero or "Due 31 Dec" not in texts or "Disease Verification" not in texts or not any("2 of 144 plants" in value for value in texts):
                    failures.append(f"today_single {width}x{height} scale {scale}: single division hero must include due date, forms and its done/total count without a duplicate card")
            if name == "today" and width >= 400:
                nodes = list(descendants(item))
                find = lambda object_name: next((node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == object_name and node.isVisible()), None)
                avatar, today_sync, refresh = find("todayAvatar"), find("syncChip"), find("todayRefresh")
                first_card = find("divisionCard")
                if avatar and today_sync:
                    center_y = lambda node: node.mapToItem(item, 0, 0).y() + node.height() / 2
                    if abs(center_y(avatar) - center_y(today_sync)) > 1:
                        failures.append(f"today {width}x{height} scale {scale}: sync touch target is not centred on avatar")
                if refresh and first_card:
                    right = lambda node: node.mapToItem(item, 0, 0).x() + node.width()
                    if abs((right(refresh) - 12) - right(first_card)) > 1:
                        failures.append(f"today {width}x{height} scale {scale}: refresh icon and division card right edges differ")
                hero, metrics_row, section = find("todayHeroCard"), find("todayMetricsRow"), find("todayDivisionSection")
                if hero and metrics_row and section:
                    bottom = lambda node: node.mapToItem(item, 0, 0).y() + node.height()
                    top = lambda node: node.mapToItem(item, 0, 0).y()
                    if abs((top(metrics_row) - bottom(hero)) - 24) > 1 or abs((top(section) - bottom(metrics_row)) - 24) > 1:
                        failures.append(f"today {width}x{height} scale {scale}: section gaps are not even 24dp")
                section = find("todayDivisionSection")
                section_card = find("divisionCard")
                heading = find("todayDivisionHeadingRow")
                if section and section_card and heading and abs(float(section.property("spacing")) - 20) > 1:
                    failures.append(f"today {width}x{height} scale {scale}: division heading to card spacing is not 20dp")
                for card in [node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == "divisionCard" and node.isVisible()]:
                    content = next((node for node in descendants(card) if isinstance(node, QQuickItem) and node.objectName() == "divisionCardContent"), None)
                    if content and card.height() + 1 < content.implicitHeight() + 40:
                        failures.append(f"today {width}x{height} scale {scale}: division card lacks content plus 20dp bottom room")
            if name == "map_forms":
                # The list is hidden before a tree is chosen: it must come back when the state changes.
                shown = item.property("guide")
                shown = shown.toVariant() if hasattr(shown, "toVariant") else dict(shown)
                item.setProperty("guide", {**shown, "state": 8}); app.processEvents()
                item.setProperty("guide", shown); app.processEvents(); app.processEvents()
                nodes = list(descendants(item))
                lists = [node for node in nodes if isinstance(node, QQuickItem) and "ListView" in node.metaObject().className() and node.isVisible()]
                form_list = next((node for node in lists if node.height() > 0), None)
                form_list = next((node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == "fieldFormList"), None)
                form_buttons = [node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == "fieldFormButton" and node.isVisible()]
                if form_list is None or not form_list.isVisible() or form_list.height() < 52 or not form_buttons:
                    failures.append(f"{name} {width}x{height}: no form can be chosen")
                fade = next((node for node in nodes if isinstance(node, QQuickItem) and node.objectName() == "formListFade"), None)
                if not form_list or form_list.height() > height * 0.4 + 1:
                    failures.append(f"map_forms {width}x{height} scale {scale}: form list exceeds its 40 percent height cap")
                elif form_list.property("contentHeight") > form_list.height() + 1 and (not fade or not fade.isVisible()):
                    failures.append(f"map_forms {width}x{height} scale {scale}: overflowing form list lacks its fade")
                elif form_list.property("contentHeight") <= form_list.height() + 1 and fade and fade.isVisible():
                    failures.append(f"map_forms {width}x{height} scale {scale}: form list fades when no rows are hidden")
            if name == "map_finish_queued_positions":
                button = next((node for node in descendants(item) if isinstance(node, QQuickItem) and node.objectName() == "primaryGuideButton" and node.isVisible()), None)
                if not button or not button.isEnabled():
                    failures.append(f"map_finish_queued_positions {width}x{height} scale {scale}: queued positions disabled the finish action")
            if name == "sync_records_and_positions":
                texts = [str(node.property("text") or "") for node in descendants(item) if isinstance(node, QQuickItem) and "QQuickText" in node.metaObject().className() and node.isVisible()]
                if not any(value.startswith("1 waiting") for value in texts) or "3 positions waiting to send" not in texts:
                    failures.append(f"sync_records_and_positions {width}x{height} scale {scale}: record and position queues are not reported separately")
            try:
                item.deleteLater()
            except RuntimeError as error:
                failures.append(f"{name} {width}x{height} scale {scale}: screen root was deleted early ({error})")
            window.close(); app.processEvents()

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
import re
for source_path in rootdir.glob("*.qml"):
    source = source_path.read_text(encoding="utf-8")
    offset = 0
    while True:
        start = source.find("Canvas", offset)
        if start < 0: break
        brace = source.find("{", start)
        if brace < 0: break
        depth, end = 1, brace + 1
        while end < len(source) and depth:
            if source[end] == "{": depth += 1
            elif source[end] == "}": depth -= 1
            end += 1
        canvas = source[brace:end]
        if (re.search(r"\broundRect\s*\(|\bPath2D\b|\.(?:ellipse|filter)\s*\(", canvas)
                or re.search(r"\b(?:c|context)\.filter\b", canvas)):
            failures.append(f"{source_path.name}: unsupported Canvas API found")
        offset = end
for failure in failures:
    print("LAYOUT CHECK FAILED:", failure)
print(f"Rendered {len(cases) * len(sizes) * 3} screen images to {output}")
sys.exit(1 if failures else 0)
