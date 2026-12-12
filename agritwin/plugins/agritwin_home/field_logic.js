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
  var near = rules && Number(rules.near_meters) || 50;
  var leave = rules && Number(rules.leave_meters) || 150;
  var maxAccuracy = rules && Number(rules.max_accuracy_meters) || 25;
  var ready = !!(state && state.ready);
  if (!fix || !fix.valid || fix.accuracy === null || fix.accuracy === undefined || !isFinite(Number(fix.accuracy))) {
    return { ready: ready, reasonCode: ready ? 'gps_lost' : 'waiting_gps' };
  }
  var accuracy = Number(fix.accuracy);
  if (!ready && accuracy <= maxAccuracy && distance >= 0 && distance <= near) return { ready: true, reasonCode: 'ready' };
  if (ready && accuracy <= maxAccuracy * 2 && distance >= 0 && distance > leave) return { ready: false, reasonCode: 'left' };
  if (ready) return { ready: true, reasonCode: accuracy > maxAccuracy ? 'gps_improve' : 'ready' };
  return { ready: false, reasonCode: accuracy > maxAccuracy ? 'gps_improve' : 'walk' };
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
