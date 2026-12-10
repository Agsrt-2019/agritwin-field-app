.pragma library

function request(method, url, form, token, callback) {
  var xhr = new XMLHttpRequest();
  xhr.open(method, url);
  xhr.setRequestHeader('Accept', 'application/json');
  if (method === 'POST') xhr.setRequestHeader('Content-Type', 'application/x-www-form-urlencoded');
  if (token) xhr.setRequestHeader('Authorization', 'token ' + token);
  xhr.onreadystatechange = function () {
    if (xhr.readyState !== XMLHttpRequest.DONE) return;
    var payload = null;
    try { payload = JSON.parse(xhr.responseText); } catch (e) {}
    callback(xhr.status, payload, xhr.responseText);
  };
  xhr.onerror = function () { callback(0, null, ''); };
  var body = null;
  if (form) {
    var parts = [];
    Object.keys(form).forEach(function (key) { parts.push(encodeURIComponent(key) + '=' + encodeURIComponent(form[key])); });
    body = parts.join('&');
  }
  xhr.send(body);
}

function post(path, form, token, callback) { request('POST', path, form, token, callback); }
function get(path, token, callback) { request('GET', path, null, token, callback); }
