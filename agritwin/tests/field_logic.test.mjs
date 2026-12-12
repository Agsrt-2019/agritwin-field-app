import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../plugins/agritwin_home/field_logic.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/m, '');
const context = {};
vm.runInNewContext(`${source}\nthis.api = { evaluateReadiness, nearestPlants, plantGate, nextPlant, outsideReasonAllowed, queueAfterCapture, flushBatch, pathTail, formScope, bearingDegrees, radarPlacement, syncStatusText, greeting, scopeFeatureForAssignment, plantsProgress, guideState, polygonDistance, distanceToDivision, compass };`, context);
const api = context.api;

// Behavior references: live_plugin.qml:330-401; live.py:408-424.
test('readiness enters at inclusive near and quality thresholds, retains lost fixes, and leaves beyond hysteresis', () => {
  const rules = { near_meters: 50, leave_meters: 150, max_accuracy_meters: 25 };
  assert.equal(api.evaluateReadiness({}, { valid: true, accuracy: 25 }, 50, rules).ready, true);
  assert.equal(api.evaluateReadiness({}, { valid: true, accuracy: 25 }, 50.01, rules).ready, false);
  assert.equal(api.evaluateReadiness({}, { valid: true, accuracy: 25.01 }, 20, rules).ready, false);
  assert.equal(api.evaluateReadiness({ ready: true }, null, -1, rules).ready, true);
  let leaving = { ready: true };
  [0, 3000, 6000].forEach(time => { leaving = api.evaluateReadiness(leaving, { valid: true, accuracy: 50, time }, 150.01, rules); });
  assert.equal(leaving.ready, false);
});

// Reference: live_plugin.qml:466-482; live.py:376-398. Plant radius already includes crown plus buffer.
test('nearestPlants sorts by local distance and truncates to four', () => {
  const plants = Array.from({ length: 6 }, (_, i) => ({ id: String(i), lat: 0, lon: i / 10000, radius_m: 8 + i, done: i === 2 }));
  const rows = api.nearestPlants(plants, 0, 0);
  assert.deepEqual(Array.from(rows, p => p.id), ['0', '1', '2', '3']);
  assert.equal(rows[0].radius_m, 8);
  assert.equal(rows[2].done, true);
});

// Reference: live_plugin.qml:483-510.
test('plant gate opens at radius, closes only beyond radius plus two, and holds for an open form', () => {
  assert.equal(api.plantGate({}, 10, 10, false).open, true);
  assert.equal(api.plantGate({ open: true }, 12, 10, false).open, true);
  assert.equal(api.plantGate({ open: true }, 12.01, 10, false).open, false);
  assert.equal(api.plantGate({ open: true }, 99, 10, true).open, true);
});

// Reference: live_plugin.qml:2010-2022.
test('outside reason requires three trimmed characters', () => {
  for (const value of ['', ' ', 'ab', ' ab ']) assert.equal(api.outsideReasonAllowed(value), false);
  assert.equal(api.outsideReasonAllowed(' abc '), true);
});

// Reference: live_plugin.qml:516-534.
test('nextPlant skips current and completed plants and chooses closest remaining', () => {
  const plants = [{ id: 'current', lat: 0, lon: 0 }, { id: 'done', lat: 0, lon: .00001 }, { id: 'far', lat: 0, lon: .00004 }, { id: 'near', lat: 0, lon: .00002 }];
  assert.equal(api.nextPlant(plants, 'current', { done: true }, 0, 0).id, 'near');
});

// Reference: live_plugin.qml:1152-1183, 1248-1281.
test('queue ignores duplicate or invalid fixes, keeps newest capacity, and flushes only acknowledged batches', () => {
  const first = api.queueAfterCapture([], { valid: true, lat: 1, lon: 2, t: 10 }, '', 3);
  const duplicate = api.queueAfterCapture(first.queue, { valid: true, lat: 1, lon: 2, t: 10 }, first.lastFixKey, 3);
  assert.equal(duplicate.queue.length, 1);
  const many = Array.from({ length: 20001 }, (_, t) => ({ t, lat: t, lon: t, r: 1 }));
  assert.equal(api.queueAfterCapture(many, { valid: true, lat: 0, lon: 0, t: 20002 }, '', 20000).queue.length, 20000);
  const queue = Array.from({ length: 501 }, (_, i) => i);
  assert.equal(api.flushBatch(queue, false).length, 501);
  assert.deepEqual(Array.from(api.flushBatch(queue, true)), [500]);
});

// Reference: live_plugin.qml:1182-1186.
test('path tail excludes cleaned cursor and points at least twenty minutes old', () => {
  const points = [{ t: 99 }, { t: 100 }, { t: 101 }, { t: 102 }];
  assert.deepEqual(Array.from(api.pathTail(points, 100, 1200101), p => p.t), [102]);
});

// Reference: live_plugin.qml:1043-1089.
test('form scope includes every overlapping division and applies edit permits by recorded_at', () => {
  const scope = { form_layers: ['a', 'b', 'c'], allowed_layers: ['a', 'b'], records_since: 'start', tracks_since: 'visit', keep_records: { a: ['returned-time'] }, edit_permits: { allow: ['returned-time', 'locked-time'], lock: ['locked-time'] }, divisions: [{ properties: { division_id: 'd1', form_layers: ['a'] } }, { properties: { division_id: 'd2', form_layers: ['b'] } }] };
  const before = api.formScope(scope, [], false, false, 'worker');
  assert.equal(before[0].visible, true);
  assert.equal(before[0].editable, false);
  assert.match(before[0].filter, /collected_by/);
  assert.equal(before[1].visible, true);
  assert.equal(before[2].visible, false);
  const at = api.formScope(scope, ['d1', 'd2'], true, true, 'worker');
  assert.equal(at[0].visible, true);
  assert.equal(at[0].editable, true);
  assert.equal(at[1].visible, true);
  assert.deepEqual(Array.from(at[0].keep_records), ['returned-time']);
  assert.match(at[0].filter, /datetime\("recorded_at"\) IN \(datetime\('returned-time'\)\)/);
  assert.match(at[0].filter, /NOT IN \(datetime\('locked-time'\)\)/);
  const noPermit = api.formScope({ ...scope, edit_permits: { allow: [], lock: [] } }, ['d1'], true, true, 'worker')[0];
  assert.equal(noPermit.editable, true);
  assert.match(noPermit.filter, /datetime\('visit'\)/);
  const lockedPermit = api.formScope({ ...scope, edit_permits: { allow: ['locked-time'], lock: ['locked-time'] } }, ['d1'], true, true, 'worker')[0];
  assert.equal(lockedPermit.editable, true);
  assert.match(lockedPermit.filter, /NOT IN \(datetime\('locked-time'\)\)/);
});

// Pure display helpers keep spatial and status math independent from QML.
test('bearing and radar placement use north-up degrees and clamp at the ring edge', () => {
  assert.ok(Math.abs(api.bearingDegrees({lat:0,lon:0},{lat:1,lon:0})) < 0.01);
  assert.ok(Math.abs(api.bearingDegrees({lat:0,lon:0},{lat:0,lon:1}) - 90) < 0.01);
  assert.deepEqual(JSON.parse(JSON.stringify(api.radarPlacement(20, 90, 10, 200, 10))), {x:190,y:100});
});

test('sync status and greeting reflect current inputs', () => {
  assert.equal(api.syncStatusText(0, false, true), 'All sent');
  assert.equal(api.syncStatusText(3, true, false), 'Sending 3…');
  assert.equal(api.syncStatusText(2, false, false), '2 waiting · no signal');
  assert.equal(api.greeting(11), 'Good morning');
  assert.equal(api.greeting(15), 'Good afternoon');
  assert.equal(api.greeting(19), 'Good evening');
});

test('scope selects the tapped assignment and skips a Submitted first feature', () => {
  const scope = { username: 'field.worker', divisions: [
    { type: 'Feature', properties: { division: 'OLD', division_id: 'OLD', assignment: 'ASN-OLD', status: 'Submitted', plants: [] } },
    { type: 'Feature', properties: { division: 'SURVEY-R1-DIV01', division_id: 'SURVEY-R1-DIV01', assignment: 'ASN-9', status: 'Assigned', forms: ['disease_verification_agritwin_x'], plants: [{ id: 'P1', lat: 12, lon: 77, r: 5, done: true }] } }
  ] };
  assert.equal(api.scopeFeatureForAssignment(scope, 'ASN-9'), scope.divisions[1]);
  assert.equal(api.scopeFeatureForAssignment(scope, ''), scope.divisions[1]);
  assert.deepEqual(JSON.parse(JSON.stringify(api.plantsProgress(scope.divisions[1], {}))), { total: 1, done: 1 });
  assert.equal(api.scopeFeatureForAssignment({ divisions: [{ properties: { status: 'Submitted' } }] }, ''), null);
});

test('guide decision covers all 16 states and keeps recording absent before arrival', () => {
  const rows = [
    [{hasWork:false},1], [{hasWork:true,newWork:true,division:'Cluster 2'},2], [{hasWork:true,loading:true},3],
    [{hasWork:true,locationOff:true},4], [{hasWork:true,fix:false},5], [{hasWork:true,fix:true,distance:1200,direction:'north-east'},6],
    [{hasWork:true,fix:true,distance:5,almost:true,accuracy:40,maxAccuracy:25},7], [{hasWork:true,fix:true,arrived:true,plants:true,progress:'142 of 144 left'},8],
    [{hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0017',distance:12,direction:'north-east'},9],
    [{hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0017',treeNear:true},10],
    [{hasWork:true,fix:true,arrived:true,plants:true,formOpen:true},11], [{hasWork:true,fix:true,arrived:true,plants:true,recorded:true},12],
    [{hasWork:true,fix:true,arrived:true,plants:false},13], [{hasWork:true,fix:true,left:true,distance:180,direction:'south'},14],
    [{hasWork:true,fix:false,wasReady:true,gpsLost:true},15], [{hasWork:true,fix:true,arrived:true,finish:true,remaining:12},16]
  ];
  for (const [input, expected] of rows) assert.equal(api.guideState(input).state, expected);
  for (const [input] of rows.slice(0, 7)) assert.equal(api.guideState(input).canRecord, false);
  assert.equal(api.guideState({hasWork:true,fix:true,arrived:true,formOpen:true,gpsLost:true}).canRecord, true);
});

test('arrival hysteresis requires three outside fixes spanning six seconds', () => {
  const rules={near_meters:10,leave_meters:12,max_accuracy_meters:25};
  let state={ready:true};
  for(const time of [0,2000,4000]) { state=api.evaluateReadiness(state,{valid:true,accuracy:10,time},20,rules); assert.equal(state.ready,true); }
  state=api.evaluateReadiness(state,{valid:true,accuracy:10,time:6000},20,rules);
  assert.equal(state.ready,false); assert.equal(state.reasonCode,'left');
});

test('division edge distance handles interior, boundary, exterior, holes and multiple polygons', () => {
  const poly={type:'Feature',geometry:{type:'Polygon',coordinates:[[[0,0],[.001,0],[.001,.001],[0,.001],[0,0]],[[.0004,.0004],[.0006,.0004],[.0006,.0006],[.0004,.0006],[.0004,.0004]]]},properties:{}};
  const inside=api.distanceToDivision(poly,.0002,.0002);
  assert.equal(inside.d,0);
  const hole=api.distanceToDivision(poly,.0005,.0005);
  assert.ok(hole.d>0 && hole.d<20);
  const outside=api.distanceToDivision(poly,.0005,.0011);
  assert.ok(outside.d>0 && outside.d<15);
  const multi={type:'Feature',geometry:{type:'MultiPolygon',coordinates:[[[[0,0],[.001,0],[.001,.001],[0,.001],[0,0]]],[[[.01,0],[.011,0],[.011,.001],[.01,.001],[.01,0]]]]},properties:{}};
  assert.equal(api.distanceToDivision(multi,.0005,.0105).d,0);
});

test('walk sequence exposes guidance and keeps layers read only until arrival', () => {
  const seq = [
    api.guideState({hasWork:true,fix:true,distance:1200,direction:'north-east'}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,progress:'142 of 144 left'}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0017',distance:12,direction:'north-east'}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0017',treeNear:true}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,formOpen:true}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,recorded:true,sent:true,tree:'B01-P0017',nextTree:'B01-P0018, 4 m'}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0018',distance:4})
  ];
  assert.deepEqual(Array.from(seq,p=>p.state),[6,8,9,10,11,12,9]);
  assert.match(seq[0].line,/1.2 km north-east/);
  assert.equal(seq[0].canRecord,false);
  assert.equal(seq[4].primary,'Save');
  assert.equal(seq[5].headline,'B01-P0017 recorded');
  assert.match(seq[5].primary,/B01-P0018/);
  const locked=api.formScope({form_layers:['f'],allowed_layers:['f'],divisions:[{properties:{division_id:'d',form_layers:['f']}}]},[],false,false,'worker')[0];
  assert.equal(locked.editable,false);
});
