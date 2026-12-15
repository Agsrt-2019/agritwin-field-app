.pragma library

function openDivisions(divisions) {
  return (divisions || []).filter(function (f) { return ['submitted', 'approved', 'completed', 'cancelled'].indexOf(String((f.properties || {}).status || '').toLowerCase()) < 0; });
}
// The division the worker opened always wins; otherwise the nearest one that still has work.
function pickDivision(divisions, assignment, current, loc) {
  var open = openDivisions(divisions);
  var chosen = assignment ? open.filter(function (f) { return String((f.properties || {}).assignment || '') === String(assignment); })[0] : null;
  if (chosen) return chosen;
  if (!open.length) return null;
  if (!loc) return open.indexOf(current) >= 0 ? current : open[0];
  var ranked = open.map(function (f) { return { feature: f, d: distanceToDivision(f, loc.lat, loc.lon).d }; }).sort(function (a, b) { return a.d - b.d; });
  var kept = ranked.filter(function (x) { return x.feature === current; })[0];
  return kept && kept.d <= ranked[0].d + 1 ? current : ranked[0].feature;
}
function scopeFeatureForAssignment(scope, assignment) {
  var divisions = scope && Array.isArray(scope.divisions) ? scope.divisions : [];
  if (assignment) {
    var match = divisions.filter(function (feature) { return String((feature.properties || {}).assignment || '') === String(assignment); })[0];
    if (match) return match;
  }
  return divisions.filter(function (feature) { var status = String((feature.properties || {}).status || '').toLowerCase(); return status === 'assigned' || status === 'in progress' || status === 'returned'; })[0] || null;
}

function plantsProgress(feature, doneMap) {
  if (!feature || !feature.properties || !Array.isArray(feature.properties.plants)) return null;
  var plants = feature.properties.plants, done = doneMap || {};
  return { total: plants.length, done: plants.filter(function (plant) { return !!plant.done || !!done[plant.id]; }).length };
}

function evaluateReadiness(state, fix, distance, rules) {
  var near = rules && rules.near_meters !== undefined ? Number(rules.near_meters) : 50;
  var leave = rules && rules.leave_meters !== undefined ? Number(rules.leave_meters) : 150;
  var maxAccuracy = rules && rules.max_accuracy_meters !== undefined ? Number(rules.max_accuracy_meters) : 25;
  var ready = !!(state && state.ready);
  if (!fix || !fix.valid || fix.accuracy === null || fix.accuracy === undefined || !isFinite(Number(fix.accuracy))) {
    return { ready: ready, reasonCode: ready ? 'gps_lost' : 'waiting_gps' };
  }
  var accuracy = Number(fix.accuracy);
  if (!ready && accuracy <= maxAccuracy && distance >= 0 && distance <= near) return { ready: true, reasonCode: 'ready' };
  if (ready && accuracy <= maxAccuracy * 2 && distance >= 0 && distance > leave) {
    var now = fix.time !== undefined ? Number(fix.time) : Date.now(), count = Number(state.leaveFixes) || 0, since = Number(state.leaveSince) || 0;
    if (!count) since = now;
    count++;
    if (count >= 3 && now - since >= 6000) return { ready: false, reasonCode: 'left', leaveFixes: count, leaveSince: since };
    return { ready: true, reasonCode: 'leaving', leaveFixes: count, leaveSince: since };
  }
  if (ready) return { ready: true, reasonCode: accuracy > maxAccuracy ? 'gps_improve' : 'ready', leaveFixes: 0, leaveSince: 0 };
  return { ready: false, reasonCode: accuracy > maxAccuracy ? 'gps_improve' : 'walk' };
}

// True when no new position has arrived for 20 seconds.
function readingIsStale(lastReadingAt, nowMs) {
  return Number(nowMs) - Number(lastReadingAt) > 20000;
}

// Steadier position. Call once for each new GNSS reading.
// The phone measures walking speed and direction separately from position, and they do not share its bounce:
// they carry the position forward, and each reading then pulls it gently towards itself.
// accuracy stays the phone's own figure (smoothed); filtering does not make the position more certain.
function steadyPosition(state, fix) {
  var ok = !!state && !!state.position && isFinite(Number(state.position.lat)) && isFinite(Number(state.position.lon)) && isFinite(Number(state.time));
  if (!fix || !fix.valid || !isFinite(Number(fix.lat)) || !isFinite(Number(fix.lon))) return { position: ok ? state.position : null, accuracy: ok ? state.accuracy : 999, state: ok ? state : null, ignored: true };
  function given(value) { return value !== null && value !== undefined && isFinite(Number(value)); }
  var lat = Number(fix.lat), lon = Number(fix.lon), time = given(fix.time) ? Number(fix.time) : Date.now(), key = fix.key || [lat, lon, time].join(',');
  var accuracy = given(fix.accuracy) && Number(fix.accuracy) > 0 ? Number(fix.accuracy) : 15;
  if (ok && key === state.key) return { position: state.position, accuracy: state.accuracy, state: state, ignored: true };
  function settle(position, acc, count, far) {
    var next = { position: position, accuracy: acc, time: time, key: key, count: count, far: far || null };
    return { position: position, accuracy: acc, state: next, ignored: false };
  }
  if (!ok || time - state.time > 20000 || time <= state.time) return settle({ lat: lat, lon: lon }, accuracy, 1);

  var dt = (time - state.time) / 1000, ky = 110540, kx = Math.max(1, 111320 * Math.cos(state.position.lat * Math.PI / 180));
  var speedKnown = given(fix.speed) && Number(fix.speed) >= 0, speed = speedKnown ? Math.min(2.5, Number(fix.speed)) : 0;
  var moving = speedKnown && speed >= 0.4, steered = moving && given(fix.direction), east = 0, north = 0;
  if (steered) { var heading = Number(fix.direction) * Math.PI / 180; east = Math.sin(heading) * speed * dt; north = Math.cos(heading) * speed * dt; }
  var baseLat = state.position.lat + north / ky, baseLon = state.position.lon + east / kx;
  var dx = (lon - baseLon) * kx, dy = (lat - baseLat) * ky, off = Math.hypot(dx, dy);
  var smoothAccuracy = state.accuracy + (accuracy - state.accuracy) * 0.3;

  // Far from where the walk can have led: a bounce, unless several readings in a row agree on the new place.
  if (off > Math.max(6, 1.5 * state.accuracy) + (moving ? speed : 0.8) * Math.min(dt, 5)) {
    var far = state.far, agrees = far && Math.hypot((lon - far.lon) * kx - east, (lat - far.lat) * ky - north) <= Math.max(3, accuracy * 0.5);
    far = { lat: lat, lon: lon, count: agrees ? far.count + 1 : 1, since: agrees ? far.since : time };
    if (far.count >= (accuracy > 12 ? 6 : 4) && time - far.since >= 3000) return settle({ lat: lat, lon: lon }, accuracy, 1);
    return settle({ lat: baseLat, lon: baseLon }, smoothAccuracy, state.count, far);
  }
  // How long a reading takes to pull the position over: longer when standing still or when the signal is weak.
  var seconds = (steered ? 6 : moving ? 2 : speedKnown && speed < 0.2 ? 10 : 5) * Math.max(0.6, Math.min(4, accuracy / 5));
  if (!speedKnown) seconds = Math.min(seconds, 2.5);
  var gain = Math.max(1 - Math.exp(-dt / seconds), 1 / (state.count + 1));
  return settle({ lat: baseLat + dy * gain / ky, lon: baseLon + dx * gain / kx }, smoothAccuracy, state.count + 1);
}

function snapshotPlantRows(plants, snapshot) {
  var old = snapshot || (plants || []).slice();
  return old.map(function (row) {
    var current = (plants || []).filter(function (plant) { return String(plant.id) === String(row.id); })[0];
    return current ? Object.assign({}, row, current) : Object.assign({}, row, { done: true });
  });
}

// The tree list keeps its order until the worker has walked 3 m or a listed tree was recorded,
// and never changes under a finger.
function plantListShouldReorder(orderedAt, fix, pressing, rowsChanged) {
  if (pressing) return false;
  if (rowsChanged) return true;
  if (!fix || !isFinite(Number(fix.lat)) || !isFinite(Number(fix.lon))) return false;
  if (!orderedAt) return true;
  var kx = 111320 * Math.cos(Number(fix.lat) * Math.PI / 180), ky = 110540;
  return Math.hypot((Number(fix.lon) - Number(orderedAt.lon)) * kx, (Number(fix.lat) - Number(orderedAt.lat)) * ky) >= 3;
}

// Keep retry timing separate from QML so it is easy to prove the backoff rules.
function locationRescue(state, now) {
  state = Object.assign({ lastEventAt: 0, resumedAt: 0, lastRestartAt: 0, inactiveSince: 0, retryDelay: 30000 }, state || {});
  now = Number(now);
  if (!state.active) {
    if (!state.inactiveSince) state.inactiveSince = now;
    if (now - state.inactiveSince >= 10000) { state.inactiveSince = now; return { action: 'activate', state: state }; }
    return { action: 'none', state: state };
  }
  state.inactiveSince = 0;
  var since = Math.max(Number(state.lastEventAt) || 0, Number(state.resumedAt) || 0, Number(state.lastRestartAt) || 0);
  if (now - since < Number(state.retryDelay || 30000)) return { action: 'none', state: state };
  state.lastRestartAt = now;
  state.retryDelay = Math.min(120000, Math.max(30000, Number(state.retryDelay || 30000) * 2));
  return { action: 'reconnect', state: state };
}

function sharedDonePlants(own, shared) {
  var result = Object.assign({}, own || {});
  Object.keys(shared || {}).forEach(function (division) { (shared[division] || []).forEach(function (id) { result[id] = true; }); });
  return result;
}

function settleRecordedCall(queue, status) {
  var pending = (queue || []).slice();
  if (status === 200 || status === 417) pending.shift();
  return pending;
}

function selectBestRecentFix(previous, current, nowMs, windowMs) {
  var window = Number(windowMs) || 10000, now = Number(nowMs) || Date.now();
  var oldValid = previous && previous.valid && isFinite(Number(previous.accuracy)) && now - Number(previous.time) >= 0 && now - Number(previous.time) <= window;
  var newValid = current && current.valid && isFinite(Number(current.accuracy));
  if (oldValid && (!newValid || Number(previous.accuracy) < Number(current.accuracy))) return previous;
  return newValid ? current : null;
}

// Match the project plugin's local tangent-plane distance and edge projection.
function polygonDistance(lat, lon, rings) {
  var kx = 111320 * Math.cos(lat * Math.PI / 180), ky = 110540;
  var inside = false, best = { d: Infinity, lat: lat, lon: lon };
  (rings || []).forEach(function (ring) {
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      var ax = (ring[j][0] - lon) * kx, ay = (ring[j][1] - lat) * ky;
      var bx = (ring[i][0] - lon) * kx, by = (ring[i][1] - lat) * ky;
      if ((ay > 0) !== (by > 0) && (bx - ax) * (-ay) / (by - ay) + ax > 0) inside = !inside;
      var dx = bx - ax, dy = by - ay, length2 = dx * dx + dy * dy;
      var t = length2 > 0 ? Math.max(0, Math.min(1, -(ax * dx + ay * dy) / length2)) : 0;
      var px = ax + t * dx, py = ay + t * dy, d = Math.sqrt(px * px + py * py);
      if (d < best.d) best = { d: d, lat: lat + py / ky, lon: lon + px / kx };
    }
  });
  if (inside) best.d = 0;
  return best;
}

function distanceToDivision(feature, lat, lon) {
  var geometry = feature && feature.geometry || {}, polygons = geometry.type === 'Polygon' ? [geometry.coordinates] : geometry.type === 'MultiPolygon' ? geometry.coordinates : [];
  var best = { d: Infinity, lat: 0, lon: 0 };
  polygons.forEach(function (polygon) { var hit = polygonDistance(lat, lon, polygon); if (hit.d < best.d) best = hit; });
  return best;
}

function compass(fromLat, fromLon, toLat, toLon) {
  var y = (toLon - fromLon) * Math.cos(fromLat * Math.PI / 180), x = toLat - fromLat;
  return ['north','north-east','east','south-east','south','south-west','west','north-west'][Math.round((((Math.atan2(y, x) * 180 / Math.PI + 360) % 360) / 45)) % 8];
}

// Whether the worker is inside, near or away from the division. For showing only; recording has its own rules.
// Each limit is wider on the way out than on the way in, so a wandering position does not make it flicker.
function clusterStatus(previousZone, input) {
  input = input || {};
  var name = String(input.name || 'your division'), d = input.distance === undefined || input.distance === null ? NaN : Number(input.distance);
  if (!input.fix || !isFinite(d) || d < 0) return { zone:'unknown', title:'Finding your location', detail:'' };
  var near = Number(input.nearMeters) > 0 ? Number(input.nearMeters) : 50, zone;
  if (d <= (previousZone === 'inside' ? 5 : 0)) zone = 'inside';
  else if (d <= near + (previousZone === 'inside' || previousZone === 'near' ? 10 : 0)) zone = 'near';
  else zone = 'away';
  var metres = d < 1 ? '1 m' : d < 1000 ? Math.round(d) + ' m' : (d / 1000).toFixed(1) + ' km';
  return { zone:zone, title:(zone === 'inside' ? 'Inside ' : zone === 'near' ? 'Near ' : 'Away from ') + name, detail:zone === 'inside' ? '' : metres + (input.direction ? ' ' + input.direction : '') };
}

function guideState(i) {
  i = i || {};
  var division = String(i.division || 'your division'), tree = String(i.tree || 'tree'), d = Number(i.distance), dir = String(i.direction || ''), acc = Number(i.accuracy), max = Number(i.maxAccuracy || 25);
  var m = d < 1000 ? Math.round(d) + ' m' : (d / 1000).toFixed(1) + ' km';
  var state, headline, line, primary = '', secondary = '', tertiary = '';
  if (i.finish) { state=16; headline='Finish ' + division + '?'; line=i.finishBlocked?'Send saved records before finishing this division.':String(i.remaining || 0) + ' trees are not recorded'; primary=i.finishing?'Finishing…':'Yes, finish'; secondary='Keep working';
    // Unrecorded trees left: a hurried press on the big button must not submit the division.
    if (Number(i.remaining) > 0 && !i.finishing) { primary='Keep working'; secondary='Yes, finish'; } }
  else if (i.gpsLost && i.wasReady && !i.formOpen) { state=15; headline='GPS signal lost'; line='Waiting for signal'; }
  else if (i.left) { state=14; headline='You left ' + division; line='Recording is paused. ' + m + (dir ? ' ' + dir : ''); primary='Directions'; secondary='Show division'; }
  else if (!i.hasWork) { state=1; headline=i.allDone?'All your divisions are done':'No work assigned yet'; line='Your supervisor will assign your next division'; primary='Refresh'; }
  else if (i.newWork) { state=2; headline=(i.sentBack?'Sent back: ':'New work: ') + division; line=i.sentBack?'Your supervisor asked for changes':String(i.due || ''); primary='Start'; secondary='Later'; }
  else if (i.loading) { state=3; headline='Preparing ' + division; line=String(i.download || 'Downloading map'); secondary=i.failed?'Retry':''; }
  else if (i.locationOff) { state=4; headline='Turn on location'; line='AgriTwin needs your location to guide you to your division'; primary='Allow location'; }
  else if (!i.fix) { state=5; headline='Finding your location'; line='Check that Location is on in your phone, then stand in the open'; secondary='Show division'; }
  else if (!i.arrived && i.almost && d >= 0 && d <= Number(i.nearMeters === undefined ? 50 : i.nearMeters)) { state=7; headline='You are at ' + division; line='±' + Math.round(acc) + ' m now, ±' + Math.round(max) + ' m needed'; }
  else if (!i.arrived) { state=6; headline='Go to ' + division; line=(i.almost ? 'About ' : '') + m + (dir ? ' ' + dir : '') + '\n' + (i.almost ? 'GPS is weak, ±' + Math.round(acc) + ' m' : 'Recording opens when you arrive'); primary='Directions'; secondary='Show division'; }
  else if (i.formOpen) { state=11; headline='QField form'; line=''; }
  else if (i.recorded) { state=12; headline=tree + ' recorded'; line=i.sent?'Sent':i.offline?'Saved on this phone':'Saved. Sending'; primary=i.nextTree?'Next tree: ' + i.nextTree:''; secondary='Add another form'; }
  else if (i.colleagueRecorded && i.chosen && !i.formOpen) { state=12; headline=tree + ' was just recorded by a colleague'; line=''; primary=i.nextTree?'Next tree: ' + i.nextTree:''; secondary='Change tree'; }
  else if (i.plants && i.chosen && (i.treeNear || i.outsideReason)) { state=10; headline=tree; line=i.outsideReason?'Outside reason given':i.otherTreesClose?'Check the tree number. Others are close by.':'Choose a form'; primary=''; secondary='Change tree'; }
  else if (i.plants && i.chosen) { state=9; headline='Walk to ' + tree; var td=Number(i.treeDistance); var tm=td<10?td.toFixed(1)+' m':td<1000?Math.round(td)+' m':(td/1000).toFixed(1)+' km'; line=tm + (i.treeDirection ? ' ' + i.treeDirection : '')+'\nForms open when you reach the tree'; primary=''; secondary='Change tree'; tertiary='Can\'t reach it?'; }
  else if (i.plants) { state=8; headline='Choose a tree'; line=String(i.progress || '') + (i.nearestTree ? (i.nearestTreeNear ? ', you are next to ' + i.nearestTreeName : ', nearest ' + i.nearestTree) : ''); primary='Go to nearest tree'; secondary="I'm done"; }
  else { state=13; headline='Recording in ' + division; line='Choose a form'; primary=''; secondary="I'm done"; }
  if (i.offline && state >= 6 && state <= 13 && state !== 11 && state !== 12) line += (line ? '\n' : '') + 'Offline. Your work is saved on this phone.';
  var ids={ Refresh:'refresh', Start:'start', Later:'later', Retry:'retry', 'Allow location':'allowLocation', 'Show division':'showDivision', 'Show me':'showMe', Directions:'directions', 'Go to nearest tree':'nearestTree', 'Yes, finish':'done', 'Change tree':'changeTree', "Can't reach it?":'cantReach', 'Next tree:':'nextTree', 'Add another form':'anotherForm', 'Keep working':'keepWorking', "I'm done":'finish' };
  function action(text) { if(text.indexOf('Next tree:')===0)return 'nextTree'; if(text.indexOf('Add another form')===0)return 'anotherForm'; return ids[text] || ''; }
  return { state:state, headline:headline, line:line, primary:primary, secondary:secondary, tertiary:tertiary, primaryAction:action(primary), secondaryAction:action(secondary), tertiaryAction:action(tertiary), mapAction:state===6?'showMe':'', finishing:!!i.finishing, finishBlocked:!!i.finishBlocked, gpsAccuracy:Number(i.accuracy), colleagueRecorded:!!i.colleagueRecorded, gpsWarning:!!i.arrived && Number(i.accuracy)>Number(i.maxAccuracy || 25) && (state===8 || state===9 || state===10 || state===13), canRecord:!!i.arrived && (!i.gpsLost || !!i.formOpen) && !i.colleagueRecorded && (state===8 || state===10 || state===11 || state===12 || state===13 || !!i.formOpen) };
}

function nearestPlants(plants, lat, lon, limit) {
  var kx = 111320 * Math.cos(Number(lat) * Math.PI / 180), ky = 110540;
  return (plants || []).map(function (p) {
    var dx = (Number(p.lon) - lon) * kx, dy = (Number(p.lat) - lat) * ky;
    return { id: p.id, lat: Number(p.lat), lon: Number(p.lon), radius_m: Number(p.radius_m !== undefined ? p.radius_m : p.r) || 0,
      distance_m: Math.sqrt(dx * dx + dy * dy), last_checked: p.last_checked || p.last_checked_at || '', done: !!p.done };
  }).sort(function (a, b) { return a.distance_m - b.distance_m; }).slice(0, limit === undefined ? 4 : limit);
}

function plantGate(state, distance, radius, formOpen) {
  var open = !!(state && state.open);
  if (distance >= 0 && distance <= radius) open = true;
  else if (open && distance > radius + 3 && !formOpen) open = false;
  if (formOpen && state && state.open) open = true;
  return { open: open, outside: !!(state && state.outsideReason), allowed: open || !!(state && state.outsideReason) || !!formOpen };
}

function nextPlant(plants, currentId, doneIds, lat, lon) {
  var done = doneIds || {};
  var choices = (plants || []).filter(function (p) { return p.id !== currentId && !p.done && !done[p.id]; });
  return nearestPlants(choices, lat, lon, 1)[0] || null;
}

function outsideReasonAllowed(reason) { return String(reason || '').trim().length >= 3; }

function queueAfterCapture(queue, fix, lastFixKey, max) {
  var result = (queue || []).slice(), key = fix && (fix.key || [Number(fix.lat).toFixed(7), Number(fix.lon).toFixed(7), fix.t || ''].join(','));
  if (!fix || !fix.valid || !isFinite(Number(fix.lat)) || !isFinite(Number(fix.lon)) || key === lastFixKey) return { queue: result, lastFixKey: lastFixKey || '' };
  result.push({ t: fix.t, lat: Number(fix.lat), lon: Number(fix.lon), acc: fix.accuracy == null ? null : Number(fix.accuracy), spd: fix.speed == null ? null : Number(fix.speed), r: 1 });
  var cap = max || 20000;
  if (result.length > cap) result.splice(0, result.length - cap);
  return { queue: result, lastFixKey: key };
}

function flushBatch(queue, accepted) {
  var items = (queue || []).slice(), sent = Math.min(items.length, 500);
  return accepted ? items.slice(sent) : items;
}

function pathTail(points, untilMs, nowMs) {
  return (points || []).filter(function (p) { return Number(p.t) > Number(untilMs || 0) && Number(nowMs) - Number(p.t) < 1200000; });
}

function formScope(scope, activeDivisionIds, ready, gateOpen, username) {
  var allowed = scope && scope.allowed_layers || [], all = scope && scope.form_layers || [];
  var divisions = scope && scope.divisions || [], active = activeDivisionIds || [];
  var listed = [];
  if (!active.length) listed = allowed.slice();
  else divisions.forEach(function (d) {
    var p = d.properties || {};
    if (active.indexOf(p.division_id) >= 0) (p.form_layers || []).forEach(function (id) { if (listed.indexOf(id) < 0) listed.push(id); });
  });
  var since = scope && scope.records_since || '', visit = scope && scope.tracks_since || '', keep = scope && scope.keep_records || {}, permits = scope && scope.edit_permits || {};
  return all.map(function (id) {
    var assigned = allowed.indexOf(id) >= 0, visible = assigned && listed.indexOf(id) >= 0;
    var own = '"collected_by" = ' + sqlText(username || '');
    var filter = '1 = 0';
    if (assigned) filter = visit ? own + ' AND (datetime("recorded_at") >= datetime(' + sqlText(visit) + ')' + ((keep[id] || []).length ? ' OR datetime("recorded_at") IN (' + keep[id].map(function (t) { return 'datetime(' + sqlText(t) + ')'; }).join(', ') + ')' : '') + ')' : (since ? own + ' AND "recorded_at" >= ' + sqlText(since) : own);
    var allowedTimes = permits.allow || [], lockedTimes = permits.lock || [];
    var permittedTimes = allowedTimes.filter(function (t) { return lockedTimes.indexOf(t) < 0; });
    var editable = visible && !!ready && !!active.length && !!gateOpen;
    if (editable) {
      var cutoff = visit || since;
      var timeChecks = [];
      if (cutoff) timeChecks.push('datetime("recorded_at") >= datetime(' + sqlText(cutoff) + ')');
      if (permittedTimes.length) timeChecks.push('datetime("recorded_at") IN (' + permittedTimes.map(function (t) { return 'datetime(' + sqlText(t) + ')'; }).join(', ') + ')');
      var permitFilter = timeChecks.length ? '(' + timeChecks.join(' OR ') + ')' : '1 = 0';
      if (lockedTimes.length) permitFilter += ' AND datetime("recorded_at") NOT IN (' + lockedTimes.map(function (t) { return 'datetime(' + sqlText(t) + ')'; }).join(', ') + ')';
      filter += ' AND ' + permitFilter;
    }
    return { layer_id: id, visible: visible, editable: editable, filter: filter, own_filter: assigned ? own : '', keep_records: keep[id] || [], edit_permits: permits };
  });
}

function sqlText(value) { return "'" + String(value).replace(/'/g, "''") + "'"; }

function bearingDegrees(from, to) {
  if (!from || !to) return NaN;
  var lat1 = Number(from.lat) * Math.PI / 180, lat2 = Number(to.lat) * Math.PI / 180;
  var dLon = (Number(to.lon) - Number(from.lon)) * Math.PI / 180;
  var y = Math.sin(dLon) * Math.cos(lat2);
  var x = Math.cos(lat1) * Math.sin(lat2) - Math.sin(lat1) * Math.cos(lat2) * Math.cos(dLon);
  return (Math.atan2(y, x) * 180 / Math.PI + 360) % 360;
}

function smoothAngle(previous, target, factor, deadBand) {
  var old = Number(previous), next = Number(target);
  if (!isFinite(old)) return ((next % 360) + 360) % 360;
  if (!isFinite(next)) return old;
  var delta = ((next - old + 540) % 360) - 180;
  if (Math.abs(delta) < Number(deadBand || 2)) return old;
  return old + delta * Math.max(0, Math.min(1, Number(factor || 0.25)));
}

function radarPlacement(distance, bearing, maxDistance, size, padding) {
  var radius = Math.max(0, Number(size) / 2 - Number(padding || 14));
  var angle = Number(bearing) * Math.PI / 180;
  var ratio = Math.min(1, Math.max(0, Number(distance) / Math.max(1, Number(maxDistance))));
  return { x: Number(size) / 2 + Math.sin(angle) * radius * ratio, y: Number(size) / 2 - Math.cos(angle) * radius * ratio };
}

function syncStatusText(queueLength, sending, online) {
  var count = Math.max(0, Number(queueLength) || 0);
  if (sending) return 'Sending ' + count + '…';
  if (!count) return 'All sent';
  return count + ' waiting' + (online ? '' : ' · no signal');
}

function greeting(hour) {
  var h = Number(hour);
  return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
}

// Corners to give QField's setExtentFromPoints (which adds 80 screen points on every side) so that
// all points end up inside the free area: left/right margin, below top, above bottom.
function fitExtent(points, width, height, top, bottom, side) {
  var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
  (points || []).forEach(function (p) { if (isFinite(p.x) && isFinite(p.y)) { minX = Math.min(minX, p.x); maxX = Math.max(maxX, p.x); minY = Math.min(minY, p.y); maxY = Math.max(maxY, p.y); } });
  if (!isFinite(minX) || !(width > 0) || !(height > 0)) return null;
  var freeW = Math.max(80, width - side * 2), freeH = Math.max(80, bottom - top);
  var unit = Math.max((maxX - minX) / freeW, (maxY - minY) / freeH, Math.abs(minX) > 360 || Math.abs(minY) > 90 ? 0.1 : 0.000001);
  var centerX = (minX + maxX) / 2, centerY = (minY + maxY) / 2 - (height / 2 - (top + bottom) / 2) * unit;
  var h = height * unit / (1 + 160 / height), w = Math.max(unit, width * unit - 160 * h / height);
  return { minX: centerX - w / 2, maxX: centerX + w / 2, minY: centerY - h / 2, maxY: centerY + h / 2, unit: unit };
}
