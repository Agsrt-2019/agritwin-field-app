.pragma library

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
    var count = Number(state && state.leaveFixes || 0) + 1;
    var since = state && state.leaveSince !== undefined ? Number(state.leaveSince) : Number(fix.time || 0);
    if (count < 3 || Number(fix.time || 0) - since < 6000) return { ready: true, reasonCode: 'ready', leaveFixes: count, leaveSince: since };
    return { ready: false, reasonCode: 'left', leaveFixes: count, leaveSince: since };
  }
  if (ready) return { ready: true, reasonCode: accuracy > maxAccuracy ? 'gps_improve' : 'ready' };
  return { ready: false, reasonCode: accuracy > maxAccuracy ? 'gps_improve' : 'walk' };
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

function guideState(i) {
  i = i || {};
  var division = String(i.division || 'your division'), tree = String(i.tree || 'tree'), d = Number(i.distance), dir = String(i.direction || ''), acc = Number(i.accuracy), max = Number(i.maxAccuracy || 25);
  var m = d < 1000 ? Math.round(d) + ' m' : (d / 1000).toFixed(1) + ' km';
  var state, headline, line, primary = '', secondary = '';
  if (i.finish) { state=16; headline='Finish ' + division + '?'; line=String(i.remaining || 0) + ' trees are not recorded'; primary='Yes, finish'; secondary='Keep working'; }
  else if (i.gpsLost && i.wasReady) { state=15; headline='GPS signal lost'; line='Your open form is safe. Waiting for signal'; }
  else if (i.left) { state=14; headline='You left ' + division; line='Recording is paused. ' + m + (dir ? ' ' + dir : ''); primary='Directions'; secondary='Show division'; }
  else if (!i.hasWork) { state=1; headline=i.allDone?'All your divisions are done':'No work assigned yet'; line='Your supervisor will assign your next division'; primary='Refresh'; }
  else if (i.newWork) { state=2; headline=(i.sentBack?'Sent back: ':'New work: ') + division; line=i.sentBack?'Your supervisor asked for changes':String(i.due || ''); primary='Start'; secondary='Later'; }
  else if (i.loading) { state=3; headline='Preparing ' + division; line=String(i.download || 'Downloading map'); secondary=i.failed?'Retry':''; }
  else if (i.locationOff) { state=4; headline='Turn on location'; line='AgriTwin needs your location to guide you to your division'; primary='Allow location'; }
  else if (!i.fix) { state=5; headline='Finding your location'; line='Stand in the open for a clear signal'; secondary='Show division'; }
  else if (!i.arrived && i.almost) { state=7; headline='You are at ' + division; line='Improving GPS: ±' + Math.round(acc) + ' m, needs ±' + Math.round(max) + ' m'; }
  else if (!i.arrived) { state=6; headline='Go to ' + division; line=m + (dir ? ' ' + dir : '') + '; Recording opens when you arrive'; primary='Directions'; secondary='Show division'; }
  else if (i.formOpen) { state=11; headline='QField form'; line=''; primary='Save'; }
  else if (i.recorded) { state=12; headline=tree + ' recorded'; line=i.sent?'Sent':i.offline?'Saved on this phone':'Sending'; primary=i.nextTree?'Next tree: ' + i.nextTree:'Add another form'; secondary='Add another form'; }
  else if (i.plants && i.chosen && (i.treeNear || i.outsideReason)) { state=10; headline=tree; line='Choose a form'; primary='Choose a form'; secondary='Change tree'; }
  else if (i.plants && i.chosen) { state=9; headline='Walk to ' + tree; line=m + (dir ? ' ' + dir : ''); secondary='Change tree'; }
  else if (i.plants) { state=8; headline='Choose a tree'; line=String(i.progress || '') + (i.nearestTree ? ', nearest ' + i.nearestTree : ''); primary='Go to nearest tree'; secondary="I'm done"; }
  else { state=13; headline='Recording in ' + division; line='Choose a form'; primary='Choose a form'; secondary="I'm done"; }
  if (i.offline && state >= 6 && state <= 13 && state !== 11 && state !== 12) line += (line ? ' · ' : '') + 'Offline; cached work is ready';
  return { state:state, headline:headline, line:line, primary:primary, secondary:secondary, canRecord:!!i.arrived && (!i.gpsLost || !!i.formOpen) && (state===8 || state===10 || state===11 || state===12 || state===13 || !!i.formOpen) };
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
  else if (open && distance > radius + 2 && !formOpen) open = false;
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
