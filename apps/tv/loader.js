/* Janala TV self-update loader (Samsung Tizen / LG webOS). Plain ES5: the oldest TVs run Chrome 56.
 * The installed .wgt / .ipk keeps a full copy of the app (LOCAL). On every start:
 *   1. if an earlier start found a newer version on the website, run that one (from the website);
 *   2. otherwise, or if the website can't be reached, or that version doesn't come up within 25 s
 *      (then it's marked bad and never tried again), run the copy inside the TV app;
 *   3. in the background, look for a newer version — it's used from the next start.
 * So one last install of the TV app, then updates arrive by themselves. */
(function () {
  var LOCAL = __LOCAL__;
  var BASE = __BASE__;
  var KEY = 'janala:tv-remote', BAD = 'janala:tv-bad';
  function get(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function set(k, v) { try { localStorage.setItem(k, v); } catch (e) {} }
  function newer(a, b) {
    a = String(a).split('.'); b = String(b).split('.');
    for (var i = 0; i < 3; i++) { var d = (+a[i] || 0) - (+b[i] || 0); if (d) return d > 0; }
    return false;
  }
  var saved = null;
  try { saved = JSON.parse(get(KEY) || 'null'); } catch (e) {}
  var bad = get(BAD);
  var use = saved && saved.v && saved.v !== bad && newer(saved.v, LOCAL.v) ? saved : null;
  window.__janalaTv = { local: LOCAL.v, running: use ? use.v : LOCAL.v, remote: !!use };

  function add(tag, attrs, done, fail) {
    var el = document.createElement(tag);
    for (var k in attrs) el.setAttribute(k, attrs[k]);
    if (done) el.onload = done;
    if (fail) el.onerror = fail;
    (tag === 'link' ? document.head : document.body).appendChild(el);
    return el;
  }
  var started = false;
  function start(m, base, onFail) {
    var css = add('link', { rel: 'stylesheet', href: base + m.css });
    add('script', { src: base + m.poly }, function () {
      if (started) return;
      started = true;
      var p = window.System && System.import(base + m.entry);
      if (p && p['catch']) p['catch'](function () { onFail && onFail(); });
    }, function () {
      css.parentNode && css.parentNode.removeChild(css);
      onFail && onFail();
    });
  }
  function local() { started = false; window.__janalaTv.running = LOCAL.v; window.__janalaTv.remote = false; start(LOCAL, '', null); }
  function giveUp() {
    // the website's version didn't come up: never try it again, start the TV's own copy fresh
    set(BAD, use.v);
    location.reload();
  }

  if (use) {
    start(use, BASE, function () { if (!started) local(); else giveUp(); });
    // it must draw the app within 25 s, or it's marked bad
    setTimeout(function () {
      var root = document.getElementById('root');
      if (!root || !root.children.length) giveUp();
    }, 25000);
  } else {
    local();
  }

  // look for a newer version for next time (quietly; nothing changes on screen now)
  setTimeout(function () {
    try {
      var x = new XMLHttpRequest();
      x.open('GET', BASE + 'tv.json?t=' + Date.now(), true);
      x.timeout = 15000;
      x.onload = function () {
        if (x.status !== 200) return;
        var m = null;
        try { m = JSON.parse(x.responseText); } catch (e) { return; }
        if (m && m.v && m.poly && m.entry && m.css && m.v !== get(BAD) && newer(m.v, LOCAL.v)) set(KEY, JSON.stringify(m));
        // the TV app was installed again with this version or newer: its own copy is the newest
        else if (saved && !newer(saved.v, LOCAL.v)) set(KEY, 'null');
      };
      x.send();
    } catch (e) {}
  }, 8000);
})();
