import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../plugins/agritwin_home/field_logic.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/m, '');
const context = {};
vm.runInNewContext(`${source}\nthis.api = { readingIsStale, fitExtent, evaluateReadiness, nearestPlants, plantGate, nextPlant, outsideReasonAllowed, queueAfterCapture, flushBatch, pathTail, formScope, bearingDegrees, radarPlacement, syncStatusText, greeting, scopeFeatureForAssignment, plantsProgress, guideState, polygonDistance, distanceToDivision, compass, pickDivision, selectBestRecentFix, steadyPosition, snapshotPlantRows, plantListShouldReorder, locationRescue, sharedDonePlants, smoothAngle, settleRecordedCall, clusterStatus };`, context);
const api = context.api;

const KX = 111320 * Math.cos(10 * Math.PI / 180);
const reading = (east, second, extra = {}) => ({ valid: true, lat: 10, lon: 20 + east / KX, time: 1000 + second * 1000, key: String(second), accuracy: 4, speed: 0, direction: null, ...extra });
const eastOf = result => (result.position.lon - 20) * KX;
const follow = (readings, state = null) => readings.map(r => { const out = api.steadyPosition(state, r); state = out.state; return out; });

test('cluster indicator holds both boundaries and formats unknown and long distances', () => {
  assert.equal(api.clusterStatus('unknown',{fix:true,distance:0,name:'Oak'}).zone,'inside');
  assert.equal(api.clusterStatus('inside',{fix:true,distance:5,name:'Oak'}).zone,'inside');
  assert.equal(api.clusterStatus('inside',{fix:true,distance:5.1,name:'Oak'}).zone,'near');
  assert.deepEqual(JSON.parse(JSON.stringify(api.clusterStatus('',{fix:true,distance:0.4,direction:'south',name:'Oak'}))),{zone:'near',title:'Near Oak',detail:'1 m south'});
  assert.equal(api.clusterStatus('near',{fix:true,distance:3,name:'Oak'}).zone,'near');
  assert.equal(api.clusterStatus('inside',{fix:true,distance:4,name:'Oak'}).detail,'');
  assert.equal(api.clusterStatus('away',{fix:true,distance:50,name:'Oak'}).zone,'near');
  assert.equal(api.clusterStatus('away',{fix:true,distance:50.1,name:'Oak'}).zone,'away');
  assert.equal(api.clusterStatus('',{fix:true,name:'Oak'}).zone,'unknown');
  assert.equal(api.clusterStatus('near',{fix:true,distance:60,name:'Oak'}).zone,'near');
  assert.equal(api.clusterStatus('near',{fix:true,distance:60.1,name:'Oak'}).zone,'away');
  assert.deepEqual(JSON.parse(JSON.stringify(api.clusterStatus('away',{fix:false}))),{zone:'unknown',title:'Finding your location',detail:''});
  assert.equal(api.clusterStatus('away',{fix:true,distance:1200,direction:'north-east',name:'Oak'}).detail,'1.2 km north-east');
});

test('steady position ignores a leap but accepts a place that several readings agree on', () => {
  const still = Array.from({ length: 10 }, (_, i) => reading(0, i));
  assert.ok(Math.abs(eastOf(follow([...still, reading(26, 10), reading(-18, 11), reading(0, 12)]).at(-1))) < 0.5);
  const moved = follow([...still, ...Array.from({ length: 4 }, (_, i) => reading(26, 10 + i))]);
  assert.ok(Math.abs(eastOf(moved.at(-2))) < 0.5);
  assert.ok(Math.abs(eastOf(moved.at(-1)) - 26) < 0.5);
});

test('steady position keeps up with a walk and does not slide while standing', () => {
  const walk = Array.from({ length: 40 }, (_, i) => reading(1.2 * i, i, { speed: 1.2, direction: 90 }));
  assert.ok(Math.abs(eastOf(follow(walk).at(-1)) - 1.2 * 39) < 1.5);
  const noHeading = walk.map(r => ({ ...r, direction: null }));
  assert.ok(Math.abs(eastOf(follow(noHeading).at(-1)) - 1.2 * 39) < 3.5);
  const bouncing = follow(Array.from({ length: 60 }, (_, i) => reading(i % 2 ? 3 : -3, i)));
  for (let i = 20; i < 60; i++) assert.ok(Math.abs(eastOf(bouncing[i]) - eastOf(bouncing[i - 1])) < 0.6);
});

test('steady position never claims more accuracy than the phone does', () => {
  assert.equal(Math.round(follow(Array.from({ length: 50 }, (_, i) => reading(0, i, { accuracy: 6 }))).at(-1).accuracy), 6);
});

test('steady position restarts after a gap and survives repeated or missing values', () => {
  const start = follow([reading(0, 0), reading(0, 1)]).at(-1);
  const gap = api.steadyPosition(start.state, reading(100, 30));
  assert.ok(Math.abs(eastOf(gap) - 100) < 0.1);
  assert.equal(api.steadyPosition(gap.state, reading(100, 30)).ignored, true);
  for (const odd of [{ accuracy: null, speed: null }, { accuracy: NaN, speed: NaN, direction: NaN }, { accuracy: 0, speed: -1 }]) {
    const out = api.steadyPosition(gap.state, reading(101, 31, odd));
    assert.ok(Number.isFinite(out.position.lat) && Number.isFinite(out.position.lon) && Number.isFinite(out.accuracy));
  }
  assert.equal(api.steadyPosition(gap.state, { valid: false }).ignored, true);
});

test('tree picker snapshot preserves row identity and order while distances change', () => {
  const opened = api.snapshotPlantRows([{id:'A',distance_m:2},{id:'B',distance_m:3},{id:'C',distance_m:5}], null);
  const updated = api.snapshotPlantRows([{id:'B',distance_m:1,done:true},{id:'A',distance_m:4},{id:'C',distance_m:2}], opened);
  assert.deepEqual(Array.from(updated, row => row.id), ['A','B','C']);
  assert.equal(updated[1].done, true);
  assert.equal(updated[0].distance_m, 4);
});

test('shared done trees combine colleague truth and this phone records', () => {
  assert.deepEqual(JSON.parse(JSON.stringify(api.sharedDonePlants({A:true,B:true}, {A:['B','C']}))), {A:true,B:true,C:true});
});

test('recorded call retry keeps old-server and network failures and drops 417', () => {
  const queue = [{plant_id:'T1'},{plant_id:'T2'}];
  assert.equal(api.settleRecordedCall(queue, 404).length, 2);
  assert.equal(api.settleRecordedCall(queue, 0).length, 2);
  assert.equal(api.settleRecordedCall(queue, 417)[0].plant_id, 'T2');
  assert.equal(api.settleRecordedCall(queue, 200)[0].plant_id, 'T2');
});

test('direction arrow smoothing crosses north and ignores tiny compass changes', () => {
  assert.ok(api.smoothAngle(359, 1, 0.5, 1) > 359 && api.smoothAngle(359, 1, 0.5, 1) < 361);
  assert.equal(api.smoothAngle(10, 11, 0.5, 2), 10);
});

test('nearby unrecorded trees replace choose-form text and colleague records offer a next step', () => {
  const close = api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'T1',treeNear:true,otherTreesClose:true});
  assert.equal(close.state, 10);
  assert.equal(close.line, 'Check the tree number. Others are close by.');
  const colleague = api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'T1',colleagueRecorded:true,nextTree:'T2, 4 m'});
  assert.equal(colleague.headline, 'T1 was just recorded by a colleague');
  assert.equal(colleague.primaryAction, 'nextTree');
  assert.equal(colleague.secondaryAction, 'changeTree');
  assert.equal(colleague.canRecord, false);
});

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
test('plant gate opens at radius, closes only beyond radius plus three, and holds for an open form', () => {
  assert.equal(api.plantGate({}, 10, 10, false).open, true);
  assert.equal(api.plantGate({ open: true }, 12, 10, false).open, true);
  assert.equal(api.plantGate({ open: true }, 13, 10, false).open, true);
  assert.equal(api.plantGate({ open: true }, 13.01, 10, false).open, false);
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

test('poor GPS never reports arrival outside the configured near edge', () => {
  const rules={near_meters:10,leave_meters:12,max_accuracy_meters:25};
  const far=api.evaluateReadiness({}, {valid:true,accuracy:100},160,rules);
  assert.equal(far.ready,false);
  assert.equal(far.reasonCode,'gps_improve');
  const guide=api.guideState({hasWork:true,fix:true,distance:160,direction:'south-west',almost:true,accuracy:100,maxAccuracy:25,division:'Cluster 2'});
  assert.equal(guide.state,6);
  assert.equal(guide.headline,'Go to Cluster 2');
  assert.equal(guide.line,'About 160 m south-west\nGPS is weak, ±100 m');
  const withinAccuracyButOutsideNear=api.evaluateReadiness({}, {valid:true,accuracy:100},80,rules);
  assert.equal(withinAccuracyButOutsideNear.ready,false);
  const nearWithWeakAccuracy=api.guideState({hasWork:true,fix:true,distance:10,nearMeters:10,almost:true,accuracy:100,maxAccuracy:25,division:'Cluster 2'});
  assert.equal(nearWithWeakAccuracy.state,7);
  assert.equal(api.guideState({hasWork:true,fix:true,distance:160,almost:true,accuracy:100,maxAccuracy:25,division:'Cluster 2'}).state,6);
});

test('a recent accurate GPS fix wins over a weaker network fix for ten seconds', () => {
  const precise={lat:12.1,lon:77.1,accuracy:14,time:1000,valid:true};
  const network={lat:12.11,lon:77.11,accuracy:100,time:9000,valid:true};
  assert.equal(api.selectBestRecentFix(precise,network,10000).accuracy,14);
  assert.equal(api.selectBestRecentFix(precise,{...network,time:12000},12000).accuracy,100);
  assert.equal(api.selectBestRecentFix(null,network,9000).accuracy,100);
});

test('guide copy scopes forms and close-tree distances to the right states', () => {
  const far=api.guideState({hasWork:true,fix:true,distance:160,direction:'south-west',division:'Cluster 2'});
  assert.equal(far.line,'160 m south-west\nRecording opens when you arrive');
  const nearest=api.guideState({hasWork:true,fix:true,arrived:true,plants:true,progress:'2 of 144 left',nearestTree:'B01-P0101, 0.0 m',nearestTreeName:'B01-P0101',nearestTreeNear:true});
  assert.equal(nearest.line,'2 of 144 left, you are next to B01-P0101');
  const forms=api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0101',treeNear:true});
  assert.equal(forms.state,10);
  const outside=api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'B01-P0101',outsideReason:true});
  assert.equal(outside.line,'Outside reason given');
});

test('arrival is immediate and departure requires three accurate fixes over six seconds', () => {
  const rules={near_meters:10,leave_meters:12,max_accuracy_meters:25};
  let state={ready:true};
  state=api.evaluateReadiness(state,{valid:true,accuracy:10},11,rules); assert.equal(state.ready,true);
  state=api.evaluateReadiness(state,{valid:true,accuracy:10},12,rules); assert.equal(state.ready,true);
  state=api.evaluateReadiness(state,{valid:true,accuracy:10,time:1000},12.01,rules); assert.equal(state.ready,true);
  state=api.evaluateReadiness(state,{valid:true,accuracy:10,time:4000},12.01,rules); assert.equal(state.ready,true);
  state=api.evaluateReadiness(state,{valid:true,accuracy:10,time:7000},12.01,rules);
  assert.equal(state.ready,false); assert.equal(state.reasonCode,'left');
});

test('weak GPS keeps an arrived worker recordable and exposes its amber accuracy warning', () => {
  const rules = { near_meters: 50, leave_meters: 150, max_accuracy_meters: 25 };
  const stillReady = api.evaluateReadiness({ ready: true }, { valid: true, accuracy: 60 }, 20, rules);
  assert.equal(stillReady.ready, true);
  const guide = api.guideState({ hasWork: true, fix: true, arrived: stillReady.ready, plants: true, chosen: true, tree: 'B01-P0017', treeNear: true, accuracy: 60, maxAccuracy: 25 });
  assert.equal(guide.state, 10);
  assert.equal(guide.canRecord, true);
  assert.equal(guide.gpsWarning, true);
  assert.equal(guide.gpsAccuracy, 60);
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
  assert.equal(seq[4].primary,'');
  assert.equal(seq[5].headline,'B01-P0017 recorded');
  assert.equal(seq[5].line,'Sent');
  assert.match(seq[5].primary,/B01-P0018/);
  const locked=api.formScope({form_layers:['f'],allowed_layers:['f'],divisions:[{properties:{division_id:'d',form_layers:['f']}}]},[],false,false,'worker')[0];
  assert.equal(locked.editable,false);
});

test('guide returns stable action ids for displayed controls and separates outside reason state', () => {
  const guides = [
    api.guideState({hasWork:false}), api.guideState({hasWork:true,newWork:true}),
    api.guideState({hasWork:true,loading:true,failed:true}), api.guideState({hasWork:true,locationOff:true}),
    api.guideState({hasWork:true,fix:false}), api.guideState({hasWork:true,fix:true,distance:100}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'T',treeDistance:20}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'T',treeNear:true,outsideReason:true}),
    api.guideState({hasWork:true,fix:true,arrived:true,plants:true,recorded:true,nextTree:'T, 4.2 m'}),
    api.guideState({hasWork:true,fix:true,left:true,distance:20}), api.guideState({hasWork:true,fix:true,arrived:true,finish:true})
  ];
  const actions = new Set(guides.flatMap(guide => [guide.primaryAction,guide.secondaryAction,guide.tertiaryAction,guide.mapAction]).filter(Boolean));
  for (const expected of ['refresh','start','later','retry','allowLocation','showDivision','showMe','directions','nearestTree','done','changeTree','cantReach','nextTree','anotherForm','finish','keepWorking']) assert.ok(actions.has(expected), `missing visible action id ${expected}`);
  assert.equal(api.guideState({hasWork:true,fix:true,distance:1200,direction:'north-east'}).line, '1.2 km north-east\nRecording opens when you arrive');
  assert.equal(api.guideState({hasWork:true,fix:true,arrived:true,plants:true,chosen:true,tree:'T',outsideReason:true,treeNear:true}).line, 'Outside reason given');
});

test('unsent record status is independent of queued position count', () => {
  assert.equal(api.syncStatusText(0, false, false), 'All sent');
  assert.equal(api.syncStatusText(1, false, false), '1 waiting · no signal');
  assert.equal(api.guideState({hasWork:true,fix:true,arrived:true,plants:true,recorded:true,sent:false,offline:false,tree:'B01-P0101'}).line,'Saved. Sending');
  assert.equal(api.guideState({hasWork:true,fix:true,arrived:true,plants:true,recorded:true,sent:false,offline:true,tree:'B01-P0101'}).line,'Saved on this phone');
});

test('the opened division wins over a nearer one and submitted work is never picked', () => {
  const box = (assignment, status, lat) => ({ properties: { assignment, status }, geometry: { type: 'Polygon', coordinates: [[[77.0, lat], [77.001, lat], [77.001, lat + 0.0005], [77.0, lat + 0.0005], [77.0, lat]]] } });
  const done = box('A11', 'Submitted', 13.001), chosen = box('A13', 'Assigned', 12.99), other = box('A14', 'Assigned', 13.002);
  const loc = { lat: 13.0005, lon: 77.0005 };
  assert.equal(api.pickDivision([done, chosen, other], 'A13', done, loc), chosen);
  assert.equal(api.pickDivision([done, chosen, other], '', done, loc), other);
  assert.equal(api.pickDivision([done], 'A11', done, loc), null);
  assert.equal(api.pickDivision([done, chosen], '', null, null), chosen);
});

test('map fit puts every point inside the free area', () => {
  for (const points of [[{x:8634000,y:1460000},{x:8634120,y:1460035}], [{x:8634000,y:1460000},{x:8634020,y:1460200}], [{x:8634000,y:1460000},{x:8634001,y:1460001}], [{x:79.569,y:12.0043},{x:79.5705,y:12.0056}]]) {
    const width = 411, height = 891, top = 320, bottom = 520;
    const e = api.fitExtent(points, width, height, top, bottom, 40);
    // what QField does: buffer by 80 screen points of the larger side, then fill the screen
    const u = Math.max((e.maxX - e.minX) / width, (e.maxY - e.minY) / height), b = 80 * u;
    const scale = Math.max((e.maxX - e.minX + 2 * b) / width, (e.maxY - e.minY + 2 * b) / height);
    const cx = (e.minX + e.maxX) / 2, cy = (e.minY + e.maxY) / 2;
    for (const p of points) {
      const sx = width / 2 + (p.x - cx) / scale, sy = height / 2 - (p.y - cy) / scale;
      assert.ok(sx >= 39 && sx <= width - 39, `x ${sx}`);
      assert.ok(sy >= top - 1 && sy <= bottom + 1, `y ${sy}`);
    }
  }
});

test('an old position counts as lost after 20 seconds without a new reading', () => {
  assert.equal(api.readingIsStale(1000, 20000), false);
  assert.equal(api.readingIsStale(1000, 21500), true);
});

test('picker reorders after a three metre walk or a newly recorded row, never during a press', () => {
  const at = { lat: 12, lon: 77 };
  assert.equal(api.plantListShouldReorder(at, { lat: 12.000009, lon: 77 }, false, false), false);
  assert.equal(api.plantListShouldReorder(at, { lat: 12.000108, lon: 77 }, true, true), false);
  assert.equal(api.plantListShouldReorder(at, { lat: 12.000108, lon: 77 }, false, false), true);
  assert.equal(api.plantListShouldReorder(at, at, false, true), true);
});

test('location rescue activates only after ten seconds, reconnects after silence and backs off', () => {
  let state = { active: false };
  let result = api.locationRescue(state, 1000); state = result.state;
  assert.equal(result.action, 'none');
  result = api.locationRescue(state, 11000); state = result.state;
  assert.equal(result.action, 'activate');
  state = { active: true, lastEventAt: 1000, resumedAt: 0, lastRestartAt: 0, retryDelay: 30000 };
  result = api.locationRescue(state, 30999); assert.equal(result.action, 'none');
  result = api.locationRescue(state, 31000); state = result.state;
  assert.equal(result.action, 'reconnect');
  assert.equal(state.retryDelay, 60000);
  assert.equal(api.locationRescue(state, 90000).action, 'none');
  assert.equal(api.locationRescue({ ...state, lastEventAt: 90000, lastRestartAt: 0, retryDelay: 30000 }, 119999).action, 'none');
});
