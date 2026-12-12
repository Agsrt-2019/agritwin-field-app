import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../plugins/agritwin_home/logic.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/m, '');
const logic = {};
vm.runInNewContext(`${source}\nthis.exports = { homeFor, divisionsView, matchDivisionMetadata, projectsToDownload, downloadIdsToStart, divisionForMap, mapPillLabel, shouldActivatePositioning, cacheIsFresh, signInError };`, logic);

test('homeFor respects saved preference and role fallback', () => {
  assert.equal(logic.exports.homeFor({ home: 'farm' }), 'farm');
  assert.equal(logic.exports.homeFor({ role: 'worker' }), 'today');
  assert.equal(logic.exports.homeFor({ role: 'owner' }), 'web');
  assert.equal(logic.exports.homeFor({}), 'today');
});

test('divisionsView sorts statuses and dates, formats badges and due dates', () => {
  const today = { divisions: [
    { id: 'assigned', status: 'Assigned', due_date: '2026-12-12' },
    { id: 'late', status: 'In Progress', due_date: '2026-12-03' },
    { id: 'returned', status: 'Returned', due_date: '2026-12-10' },
    { id: 'nodate', status: 'Assigned' },
    { id: 'progress', status: 'In Progress', due_date: '2026-12-11' }
  ] };
  const result = logic.exports.divisionsView(today, '2026-12-10T12:00:00Z');
  assert.deepEqual(Array.from(result, x => x.key), ['returned', 'late', 'progress', 'assigned', 'nodate']);
  assert.equal(result[0].badge, 'Sent back');
  assert.equal(result[1].due_label, 'Overdue · 3 Dec');
  assert.equal(result[2].badge, 'In progress');
  assert.equal(result[3].badge, 'To do');
  assert.equal(result[3].due_label, 'Due 12 Dec');
  assert.equal(result[4].due_label, '');
});

test('mobile today contract maps assignment, division, label, project and readable forms', () => {
  const today = { updated_at: '2026-12-12T09:00:00Z', divisions: [{ assignment: 'ASN-9', division: 'SURVEY-R1-DIV01', division_label: 'Cluster 1 (B03, 151 plants)', farm: 'Test farm', due: null, status: 'Assigned', forms: ['disease_verification_agritwin_x'], qfield_project_id: 'cb9a5ce9-6538-44ef-b323-d1bae6b06dfa' }], projects: ['cb9a5ce9-6538-44ef-b323-d1bae6b06dfa'] };
  const [division] = logic.exports.divisionsView(today, '2026-12-12T09:00:00Z');
  assert.equal(division.key, 'ASN-9'); assert.equal(division.division_id, 'SURVEY-R1-DIV01');
  assert.equal(division.title, 'Cluster 1 (B03, 151 plants)'); assert.equal(division.subtitle, 'Test farm');
  assert.equal(division.project, today.projects[0]); assert.deepEqual(Array.from(division.forms), ['Disease verification']);
});

test('projectsToDownload returns only non-local ids', () => {
  assert.deepEqual(Array.from(logic.exports.projectsToDownload({ projects: [{ id: 'a' }, { id: 'b' }, 'c'] }, ['b'])), ['a', 'c']);
});

test('map entry keeps the loaded division and otherwise prefers the selected open assignment', () => {
  const rows = [{ assignment: 'submitted', badge: 'Submitted' }, { assignment: 'a', badge: 'To do' }, { assignment: 'b', badge: 'In progress' }];
  assert.equal(logic.exports.divisionForMap(rows, true, 'a'), null);
  assert.equal(logic.exports.divisionForMap(rows, false, 'b').assignment, 'b');
  assert.equal(logic.exports.divisionForMap(rows, false, 'missing').assignment, 'a');
});

test('downloads restart while excluding only local projects and the active download', () => {
  assert.deepEqual(Array.from(logic.exports.downloadIdsToStart({ projects: ['local', 'active', 'next'] }, ['local'], 'active')), ['next']);
  assert.deepEqual(Array.from(logic.exports.downloadIdsToStart({ projects: ['next'] }, [], '')), ['next']);
});

test('positioning activates once per screen entry and map pill reflects download phase', () => {
  assert.equal(logic.exports.shouldActivatePositioning('field', 'field'), false);
  assert.equal(logic.exports.shouldActivatePositioning('field', 'map'), true);
  assert.equal(logic.exports.mapPillLabel(true, true), 'Downloading map');
  assert.equal(logic.exports.mapPillLabel(false, true), 'Preparing map');
  assert.equal(logic.exports.mapPillLabel(false, false), 'No division assigned');
});

test('metadata lookup follows assignment after display sorting', () => {
  const sourceRows = [{ assignment: 'ASN-9', forms: ['disease_verification_agritwin_x'] }, { assignment: 'ASN-2', forms: ['crop_check_agritwin_x'] }];
  const viewRows = [{ assignment: 'ASN-2', key: 'ASN-2' }, { assignment: 'ASN-9', key: 'ASN-9' }];
  assert.equal(logic.exports.matchDivisionMetadata(viewRows[0], sourceRows).forms[0], 'crop_check_agritwin_x');
  assert.equal(logic.exports.matchDivisionMetadata(viewRows[1], sourceRows).forms[0], 'disease_verification_agritwin_x');
});

test('cacheIsFresh has a twelve hour boundary', () => {
  assert.equal(logic.exports.cacheIsFresh('2026-12-10T01:00:00Z', '2026-12-10T12:00:00Z'), true);
  assert.equal(logic.exports.cacheIsFresh('2026-12-09T23:00:00Z', '2026-12-10T12:00:00Z'), false);
});

test('signInError maps all specified statuses', () => {
  assert.equal(logic.exports.signInError(401, 'x'), 'Wrong username or password.');
  assert.equal(logic.exports.signInError(417, 'invalid'), 'invalid');
  assert.equal(logic.exports.signInError(400, 'bad'), 'bad');
  assert.equal(logic.exports.signInError(0, ''), 'No connection. Check your signal and try again.');
  assert.equal(logic.exports.signInError(429, ''), 'Too many attempts. Wait 10 minutes.');
});
