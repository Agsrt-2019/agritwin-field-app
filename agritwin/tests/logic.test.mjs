import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../plugins/agritwin_home/logic.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/m, '');
const logic = {};
vm.runInNewContext(`${source}\nthis.exports = { homeFor, divisionsView, projectsToDownload, cacheIsFresh, signInError };`, logic);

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

test('projectsToDownload returns only non-local ids', () => {
  assert.deepEqual(Array.from(logic.exports.projectsToDownload({ projects: [{ id: 'a' }, { id: 'b' }, 'c'] }, ['b'])), ['a', 'c']);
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
