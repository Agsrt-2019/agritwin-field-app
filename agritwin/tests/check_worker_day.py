"""Runs the real plugin through a worker's day against a stand-in server that can go offline, hang or answer late."""
import json, os, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

here = os.path.dirname(os.path.abspath(__file__))
harness = open(os.path.join(here, 'check_plugin_loads.py'), encoding='utf-8').read().split("def accelerate_active_timers")[0]
__file__ = os.path.join(here, 'check_plugin_loads.py')
exec(compile(harness, __file__, 'exec'))
from PySide6.QtQml import QQmlExpression

P1, P2 = 'cb9a5ce9-6538-44ef-b323-d1bae6b06dfa', 'aaaaaaaa-0000-0000-0000-000000000002'
def division(n, trees): return {'type': 'Feature', 'geometry': {'type': 'Polygon', 'coordinates': [[[20, 10], [20.001, 10], [20.001, 10.001], [20, 10]]]},
                         'properties': {'assignment': f'ASN-{n}', 'division_id': f'DIV-{n}', 'status': 'In Progress', 'plants': [{'id': t, 'lat': 10.0001, 'lon': 20.0005, 'r': 3} for t in trees], 'form_layers': []}}
class State: mode = 'ok'; calls = []; points = []; submitted = []; lose_finish_reply = False; gate = threading.Event()
def scope(project):
    rows = [division(1, ['X-A', 'X-B']), division(3, ['X-E'])] if project == P1 else [division(2, ['X-C', 'X-D'])]
    return [d for d in rows if d['properties']['division_id'] not in State.submitted]
class Server(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def answer(self, status, body):
        data = json.dumps(body).encode()
        try:
            self.send_response(status); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(data))); self.end_headers(); self.wfile.write(data)
        except OSError: pass
    def do_GET(self): self.answer(200, {'message': {'divisions': [], 'projects': []}})
    def do_POST(self):
        name = self.path.rsplit('.', 1)[-1]; body = json.loads(self.rfile.read(int(self.headers.get('Content-Length') or 0)) or b'{}')
        State.calls.append(name); mode = State.mode
        if mode == 'offline': self.close_connection = True; self.connection.close(); return
        if mode == 'hang' or (mode == 'late' and name in ('app_scope', 'app_ingest') and body.get('project_id') == P1): State.gate.wait(20)
        open_rows = scope(body.get('project_id'))
        closed = {'exception': 'frappe.exceptions.ValidationError: This project is not open for you.'}
        if name == 'app_scope': return self.answer(200, {'message': {'username': 'worker', 'tracks_since': 'visit-1', 'divisions': open_rows, 'form_layers': [], 'allowed_layers': []}}) if open_rows else self.answer(417, closed)
        if name == 'app_ingest':
            if not open_rows: return self.answer(417, closed)
            State.points += [(body['project_id'], p['t']) for p in body['points']]; return self.answer(200, {'message': {'accepted': len(body['points'])}})
        if name == 'app_finish_division':
            State.submitted.append(body['division_id'])
            if State.lose_finish_reply: State.lose_finish_reply = False; self.close_connection = True; self.connection.close(); return
            return self.answer(200, {'message': {'status': 'Submitted'}})
        self.answer(200, {'message': {}})
server = ThreadingHTTPServer(('127.0.0.1', 0), Server); server.daemon_threads = True; threading.Thread(target=server.serve_forever, daemon=True).start()
base = f'http://127.0.0.1:{server.server_port}'

def js(code):
    expression = QQmlExpression(eng.contextForObject(obj), obj, 'JSON.stringify((function () { ' + code + ' })())'); value = expression.evaluate()
    if expression.hasError(): raise AssertionError(expression.error().toString())
    value = value[0] if isinstance(value, tuple) else value
    return json.loads(value) if isinstance(value, str) else value
def run(seconds=0.4):
    end = time.time() + seconds
    while time.time() < end: app.processEvents(); time.sleep(0.005)
failures = []
def check(label, ok, seen=''):
    print(('PASS ' if ok else 'FAIL ') + label + ('' if ok else f' — saw {seen}'))
    if not ok: failures.append(label)
def open_division(n, project): js(f"openDivision({{project: '{project}', assignment: 'ASN-{n}', title: 'Cluster {n}', badge: 'In progress'}})")
def restart():  # what a killed app has left: only the saved settings
    js("resetSessionState(true); username = 'worker'; fieldOnline = false; screen = 'today'")

project._local_path = '/local/field-package.qgs'
from PySide6.QtQml import QQmlEngine
for owned in (project, project_obj): QQmlEngine.setObjectOwnership(owned, QQmlEngine.ObjectOwnership.CppOwnership)  # the script engine must not collect them
js(f"config = {{ agritwinUrl: '{base}', qfieldcloudUrl: '{base}' }}; token = 'test'; username = 'worker'; apiRoot = '{base}/api/method/x.'; cloudConnection.username = 'worker'")

open_division(1, P1); run()
check('division opens with its trees', js("return activeDivision && activeDivision.properties.plants.length") == 2)

js("currentFix = {lat: 10.0001, lon: 20.0005}; chosenPlant = {id: 'X-A', lat: 10.0001, lon: 20.0005, radius_m: 3, distance_m: 1}; onFieldFormSaved()"); run()
check('saved tree counts as recorded', js("return Object.keys(donePlants)") == ['X-A'])

# "Can't reach it?" must not stick: closing that panel in any way, "Change tree" has to list the trees again.
tree_b = "{id: 'X-B', lat: 10.0001, lon: 20.0005, radius_m: 3, distance_m: 9}"
reason_field = obj.findChild(QObject, 'outsideReasonField')
js(f"screen = 'field'; chosenPlant = {tree_b}; dispatchFieldAction('cantReach', '')")
check('"Can\'t reach it?" asks for a reason', js("return divisionScreen.pickerOpen && divisionScreen.pickerReasonShown"))
reason_field.setProperty('text', 'flooded row')
js("divisionScreen.pickerOpen = false"); js("dispatchFieldAction('changeTree', '')")
check('"Change tree" lists the trees after "Can\'t reach it?"', js("return divisionScreen.pickerOpen && !divisionScreen.pickerReasonShown"))
js("divisionScreen.pickerOpen = false"); js("dispatchFieldAction('cantReach', '')")
check('a reason typed for one tree is not kept for the next', reason_field.property('text') == '', reason_field.property('text'))
js("divisionScreen.dismissModalForBack(); recordedNextPlant = null; advanceToNextTree()")
check('the next-tree list is not the reason panel', js("return divisionScreen.pickerOpen && !divisionScreen.pickerReasonShown"))
js("divisionScreen.pickerOpen = false; chosenPlant = null; screen = 'today'")

# After a restart nothing has counted the unsent records yet, and Today must not say "All sent".
project.setDeltasCount(3); js("screen = 'signin'; fieldScope = null; activeDivision = null; unsentRecords = 0"); js("screen = 'today'"); run(0.2)
check('Today shows records still waiting after a restart', js("return unsentRecords") == 3, js("return unsentRecords"))

# The cluster indicator and the compass marker follow the worker's real position, and need no arrival.
def stand(lat, lon): js(f"positionSource = {{active: true, positionInformation: {{latitudeValid: true, longitudeValid: true, latitude: {lat}, longitude: {lon}, haccValid: true, hacc: 4, speedValid: true, speed: 0, directionValid: false, utcDateTime: String(Math.random())}}}}; steadyFilterState = null; evaluateFieldState()")
def shown(): return js("return [divisionScreen.clusterStatus.zone, divisionScreen.clusterStatus.title, divisionScreen.clusterStatus.detail, isFinite(divisionScreen.compassTarget) ? Math.round(divisionScreen.compassTarget) : null]")
project.setDeltasCount(0); open_division(1, P1); run(); source_before = obj.property('positionSource'); js("chosenPlant = null")
stand(9.998, 20.0005); seen = shown(); check('221 m south of the division shows Away, marker north', seen[0] == 'away' and seen[2] == '221 m north' and seen[3] in (0, 360), seen)
stand(9.9998, 20.0005); seen = shown(); check('22 m away shows Near', seen[0] == 'near' and seen[2] == '22 m north', seen)
stand(10.0003, 20.0008); seen = shown(); check('in the division shows Inside and no marker', seen[0] == 'inside' and seen[2] == '' and seen[3] is None, seen)
stand(9.99997, 20.0005); check('3 m over the edge still shows Inside', shown()[0] == 'inside', shown())
js("chosenPlant = {id: 'X-B', lat: 10.0001, lon: 20.0008, radius_m: 3, distance_m: 30}"); stand(10.0001, 20.0004); check('the marker points to the chosen tree', shown()[3] == 90, shown())
js("positionSource = null; evaluateFieldState()"); js("bestRecentFix = null; evaluateFieldState()"); check('no position shows Finding your location', shown()[:2] == ['unknown', 'Finding your location'], shown())
obj.setProperty('positionSource', source_before); js("chosenPlant = null; steadyFilterState = null")

# The open tree list follows a worker who walks on, but not GPS wander, and never moves under a finger.
picker = obj.findChild(QObject, 'plantPicker')
def plant_rows(): value = picker.property('plantRows'); return value.toVariant() if hasattr(value, 'toVariant') else value
def rows(): return [int(row['id'][2:]) for row in plant_rows()[:5]]
def at_tree(n): stand(10.0001, 20.0002 + n * 5 / 109600)
done_before = js('return donePlants'); js("screen = 'field'; donePlants = {}; chosenPlant = null; var trees = []; for (var i = 0; i < 12; i++) trees.push({id: 'X-' + i, lat: 10.0001, lon: 20.0002 + i * 5 / 109600, r: 3}); activeDivision.properties.plants = trees")
at_tree(0); js("dispatchFieldAction('changeTree', '')"); check('the list opens nearest first', rows() == [0, 1, 2, 3, 4], rows())
at_tree(0.55); check('2.7 m does not reorder the list', rows() == [0, 1, 2, 3, 4], rows())
picker.setProperty('pressing', True); at_tree(6.1); check('nor does a walk while a finger is down', rows() == [0, 1, 2, 3, 4], rows())
picker.setProperty('pressing', False); at_tree(6.1); check('walking on lists the trees that are near now', rows() == [6, 7, 5, 8, 4], rows())
js("donePlants = {'X-6': true}"); at_tree(6.1); check('a listed tree that gets recorded stays marked', [row['done'] for row in plant_rows() if row['id'] == 'X-6'] == [True], rows())
js(f"divisionScreen.pickerOpen = false; donePlants = {json.dumps(done_before)}; screen = 'today'")

# Location that goes quiet is started again by the app, with growing pauses, and only when the worker has it on.
settings_item = win.findChild(QObject, 'positioningSettings')
def quiet(seconds, active='true'): js(f"lastPositionEventAt = 0; locationRestartedAt = 0; locationRetryDelay = 30000; locationInactiveSince = Date.now() - {seconds} * 1000; locationResumedAt = Date.now() - {seconds} * 1000; positionSource = {{calls: [], active: {active}, triggerDisconnectDevice: function () {{ positionSource.calls.push('off'); }}, triggerConnectDevice: function () {{ positionSource.calls.push('on'); }}}}; rescueLocation()")
win.show(); win.requestActivate(); run(0.3); check('the test app is in the foreground', js("return Qt.application.state === Qt.ApplicationActive"))
settings_item.setProperty('positioningActivated', True)
quiet(20); check('20 s of quiet is left alone', js("return positionSource.calls") == [], js("return positionSource.calls"))
quiet(31); check('31 s of quiet restarts location', js("return positionSource.calls") == ['off', 'on'], js("return positionSource.calls"))
js("rescueLocation()"); check('and not again at once', js("return positionSource.calls.length") == 2)
js("locationRestartedAt = Date.now() - 45000; rescueLocation()"); check('the next try waits longer', js("return positionSource.calls.length") == 2)
js("locationResumedAt = 0; locationRestartedAt = Date.now() - 61000; rescueLocation()"); check('a minute later it tries again', js("return positionSource.calls.length") == 4)
quiet(11, 'false'); check('location that switched itself off is switched on', js("return positionSource.active") is True)
settings_item.setProperty('positioningActivated', False); quiet(60); check('location the worker switched off stays off', js("return positionSource.calls") == [])
obj.setProperty('positionSource', source_before); js("bestRecentFix = null; steadyFilterState = null")

# Records must leave from every screen, not only while their division is open.
def no_division_open(screen): projects._current_project_id = ''; projects.currentProjectIdChanged.emit(); project.setDeltasCount(3); project.push_calls.clear(); js(f"fieldScope = null; activeDivision = null; signOutAfterSync = false; screen = '{screen}'; refreshUnsentRecords()")
js(f"todayData = {{projects: ['{P1}']}}"); no_division_open('sync')
js("sendEverything()"); run(0.2)
check('"Send now" sends without a division open', project.push_calls == [False] and js("return unsentRecords") == 0, (project.push_calls, js("return unsentRecords")))
no_division_open('today'); js("sendWaitingRecords()"); run(0.2)
check('waiting records are sent from Today', project.push_calls == [False], project.push_calls)
no_division_open('today'); js("autoSend = false; sendWaitingRecords()"); run(0.2)
check('but not when automatic sending is off', project.push_calls == [], project.push_calls); js("autoSend = true")
no_division_open('me'); js("fieldQueue = []; signOut()")
check('signing out warns about records of a division that is not open', js("return pendingDialog.visible"))
project.push_error = True; js("pendingDialog.accept()"); run(0.3)
check('"Sync first" keeps the worker signed in when sending fails', project.push_calls == [False] and js("return token") == 'test', (project.push_calls, js("return screen")))
project.push_error = False; js("signOutAfterSync = false; pendingDialog.close()"); project.setDeltasCount(0)
projects._current_project_id = P1; projects.currentProjectIdChanged.emit()
open_division(1, P1); run()

State.mode = 'offline'; restart(); open_division(1, P1); run()
check('recorded trees survive a restart without internet', js("return Object.keys(donePlants)") == ['X-A'], js("return Object.keys(donePlants)"))
check('the division still opens without internet', js("return !!activeDivision") is True)
js("currentFix = {lat: 10.0001, lon: 20.0005}; chosenPlant = {id: 'X-B', lat: 10.0001, lon: 20.0005, radius_m: 3, distance_m: 1}; onFieldFormSaved()"); run()
restart(); State.mode = 'ok'; open_division(1, P1); run()
check('both trees are still recorded after going back online', sorted(js("return Object.keys(donePlants)")) == ['X-A', 'X-B'], js("return Object.keys(donePlants)"))

js("chosenPlant = {id: 'X-A', lat: 10.0001, lon: 20.0005, radius_m: 3, distance_m: 1}; outsideReason = 'fence'; finishRequested = true; fieldGuide = FieldLogic.guideState({hasWork: true, fix: true, distance: 80})")
js(f"selectTodayDivision({{project: '{P2}', assignment: 'ASN-2', title: 'Cluster 2', badge: 'In progress'}})"); run()
check('pressing another division opens that one', js("return [fieldProjectId, activeDivision.properties.assignment]") == [P2, 'ASN-2'], js("return [fieldProjectId, activeDivision && activeDivision.properties.assignment]"))
check('tree, reason and finish question do not carry over', js("return [chosenPlant, outsideReason, finishRequested]") == [None, '', False], js("return [chosenPlant, outsideReason, finishRequested]"))
check('recorded trees belong to their own division map', js("return Object.keys(donePlants)") == [])

open_division(1, P1); run(); State.mode = 'late'; State.gate.clear(); State.points.clear()
js("fieldQueue = [{t: 1, lat: 10, lon: 20}, {t: 2, lat: 10, lon: 20}]; uploadPositions(); loadFieldScope()"); run(0.2)
open_division(2, P2); js("fieldQueue = [{t: 91, lat: 10, lon: 20}]; persistQueue()"); run(0.2); State.gate.set(); run(0.6)
check('a late reply does not touch the division open now', js("return [activeDivision.properties.assignment, fieldQueue.length, fieldScope.divisions[0].properties.division_id]") == ['ASN-2', 1, 'DIV-2'], js("return [activeDivision && activeDivision.properties.assignment, fieldQueue.length]"))
State.mode = 'ok'; open_division(1, P1); run()
check('positions sent late are not sent twice', js("return fieldQueue.length") == 0, js("return fieldQueue"))

State.mode = 'hang'; State.gate.clear(); js("finishDivision(activeDivision)"); run(0.2)
check('finishing is in progress', js("return finishInFlight") is True)
js("finishSince = Date.now() - 46000"); run(3.4)
check('a hung finish gives up and offers another try', js("return [finishInFlight, finishRequested]") == [False, True], js("return [finishInFlight, finishRequested]"))
State.mode = 'ok'; State.gate.set(); run()
check('if the hung finish gets through after all, it is accepted', js("return [screen, activeDivision]") == ['today', None], js("return [screen, finishRequested]"))
State.submitted.clear(); open_division(1, P1); run(); State.mode = 'offline'; js("finishDivision(activeDivision)"); run()
check('finishing without internet keeps the division open', js("return [!!activeDivision, finishInFlight, finishRequested]") == [True, False, True])
check('and says why', 'connection' in js("return fieldMessage"), js("return fieldMessage"))

State.mode = 'ok'; State.points.clear(); State.calls.clear(); State.lose_finish_reply = True; State.submitted.clear()
js("fieldQueue = []; for (var i = 0; i < 1200; i++) fieldQueue.push({t: 1000 + i, lat: 10, lon: 20}); finishDivision(activeDivision)"); run(1.5)
check('the whole walked path is sent before finishing', len(State.points) == 1200 and State.calls.index('app_finish_division') == 3, (len(State.points), State.calls[:6]))
check('a lost reply offers another try', js("return finishRequested") is True)
js("finishDivision(activeDivision)"); run(1.0)
check('trying again completes it and returns to Today', js("return [screen, activeDivision, finishRequested]") == ['today', None, False], js("return [screen, finishRequested, fieldMessage]"))
check('only that division is closed', js(f"return JSON.parse(settings.value(fieldScopeKey('{P1}'), '{{}}')).divisions.map(function (d) {{ return d.properties.assignment; }})") == ['ASN-3'])
open_division(2, P2); run(); js("finishDivision(activeDivision)"); run(1.0); js(f"fieldProjectId = '{P2}'; screen = 'field'; loadFieldScope()"); run()
check('after the last division the app says done, not offline', js("return [fieldGuide.headline, fieldMessage, fieldOnline]") == ['All your divisions are done', '', True], js("return [fieldGuide.headline, fieldMessage, fieldOnline]"))

js("username = 'second'; cloudConnection.username = 'second'"); State.mode = 'offline'; open_division(1, P1); run()
check('another worker on the same phone sees none of the first one\'s trees', js("return [Object.keys(donePlants).length, fieldQueue.length, fieldScope]") == [0, 0, None], js("return [Object.keys(donePlants), fieldQueue.length, !!fieldScope]"))
bad = [w for w in warnings if 'TypeError' in w or 'ReferenceError' in w]
for w in bad: print('QML WARNING:', w)
print('worker-day-ok' if not failures and not bad else 'WORKER DAY FAILED'); sys.stdout.flush()
os._exit(0 if not failures and not bad else 1)
