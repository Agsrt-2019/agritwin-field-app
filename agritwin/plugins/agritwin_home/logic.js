.pragma library

function homeFor(signIn) {
  if (signIn && signIn.home) return signIn.home;
  var role = String(signIn && (signIn.role || signIn.user_type || signIn.userType) || '').toLowerCase();
  return role === 'owner' || role === 'supervisor' || role === 'admin' ? 'web' : 'today';
}

function divisionsView(today, nowIso) {
  var source = today && Array.isArray(today.divisions) ? today.divisions : (today && Array.isArray(today.assignments) ? today.assignments : []);
  var now = new Date(nowIso || Date.now());
  var todayKey = now.toISOString().slice(0, 10);
  function statusOf(item) { return String(item.status || item.state || '').toLowerCase(); }
  function priority(item) {
    var s = statusOf(item);
    if (s.indexOf('return') >= 0 || s.indexOf('sent back') >= 0) return 0;
    if (s.indexOf('progress') >= 0) return 1;
    return 2;
  }
  function due(item) { return item.due_date || item.due || item.due_at || ''; }
  return source.map(function (item) {
    var rawDue = due(item), date = rawDue ? new Date(String(rawDue).slice(0, 10) + 'T00:00:00Z') : null;
    var dateKey = date && !isNaN(date.getTime()) ? date.toISOString().slice(0, 10) : '';
    var label = '';
    if (dateKey === todayKey) label = 'Due today';
    else if (dateKey && dateKey === new Date(Date.parse(todayKey + 'T00:00:00Z') + 86400000).toISOString().slice(0, 10)) label = 'Due tomorrow';
    else if (dateKey && dateKey < todayKey) label = 'Overdue · ' + date.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'UTC' });
    else if (dateKey) label = 'Due ' + date.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'UTC' });
    var p = priority(item);
    var formNames = Array.isArray(item.forms) ? item.forms.map(function (form) { var value = String(typeof form === 'string' ? form : form.name || form.title || ''); value = value.replace(/_agritwin.*$/i, '').replace(/_/g, ' ').trim().toLowerCase(); return value ? value.charAt(0).toUpperCase() + value.slice(1) : ''; }).filter(Boolean) : [];
    var badge = p === 0 ? 'Sent back' : p === 1 ? 'In progress' : /submitted|complete|completed|closed/.test(statusOf(item)) ? 'Submitted' : 'To do';
    return { key: String(item.assignment || item.id || item.key || item.division_id || ''), assignment: String(item.assignment || ''), division_id: String(item.division || item.division_id || ''), title: String(item.division_label || item.title || item.name || item.division_name || 'Division'), subtitle: String(item.farm || item.subtitle || item.project_name || ''), badge: badge, due_label: label, project: item.qfield_project_id || item.project || item.project_id || '', forms: formNames, _priority: p, _due: dateKey };
  }).sort(function (a, b) { return a._priority - b._priority || (a._due ? (b._due ? a._due.localeCompare(b._due) : -1) : (b._due ? 1 : 0)); }).map(function (item) { delete item._priority; delete item._due; return item; });
}

function projectsToDownload(today, localProjectIds) {
  var local = localProjectIds || [];
  return (today && Array.isArray(today.projects) ? today.projects : []).map(function (p) { return typeof p === 'string' ? p : p.id || p.project_id; }).filter(function (id) { return !!id && local.indexOf(id) < 0; });
}

function downloadIdsToStart(today, localProjectIds, inFlightId) {
  return projectsToDownload(today, localProjectIds).filter(function (id) { return String(id) !== String(inFlightId || ''); });
}

function divisionForMap(divisions, activeDivisionLoaded, selectedAssignment) {
  if (activeDivisionLoaded) return null;
  var rows = divisions || [];
  var selected = rows.filter(function (row) { return String(row.assignment || row.key || '') === String(selectedAssignment || '') && row.badge !== 'Submitted'; })[0];
  return selected || rows.filter(function (row) { return row.badge !== 'Submitted'; })[0] || null;
}

function mapPillLabel(isDownloading, pending) {
  return isDownloading ? 'Downloading map' : pending ? 'Preparing map' : 'No division assigned';
}

function shouldActivatePositioning(previousEntry, entry) {
  return !!entry && String(previousEntry || '') !== String(entry);
}

function matchDivisionMetadata(viewItem, sourceDivisions) {
  var assignment = String(viewItem && (viewItem.assignment || viewItem.key) || '');
  return (sourceDivisions || []).filter(function (item) { return String(item.assignment || '') === assignment; })[0] || {};
}

function cacheIsFresh(updatedAtIso, nowIso) {
  var age = new Date(nowIso || Date.now()).getTime() - new Date(updatedAtIso).getTime();
  return isFinite(age) && age >= 0 && age < 12 * 60 * 60 * 1000;
}

function signInError(httpStatus, serverMessage) {
  if (httpStatus === 401) return 'Wrong username or password.';
  if (httpStatus === 417 || httpStatus === 400) return serverMessage || 'Sign in failed.';
  if (httpStatus === 0) return 'No connection. Check your signal and try again.';
  if (httpStatus === 429) return 'Too many attempts. Wait 10 minutes.';
  return serverMessage || 'Sign in failed. Please try again.';
}
