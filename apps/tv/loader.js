/* Janala TV self-update loader (Samsung Tizen / LG webOS / any Smart TV).
 * Pure ES5 only: works even on Chromium 38 (LG webOS 3.x) and legacy WebKit.
 * On every start:
 *   1. Shows a lightweight animated Bangla loading screen (never a blank black screen).
 *   2. If an earlier start found a newer version on the website, runs that one;
 *      if it fails or doesn't mount within 25 s, marks it bad and falls back to the TV's own copy.
 *   3. If even the local copy fails or hits a fatal error, shows an animated Bangla error screen
 *      with device/engine info and a remote-friendly Retry button.
 *   4. In the background, checks for a newer version for the next launch. */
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
  function esc(s) {
    return String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }
  function detectDevice() {
    var ua = (navigator && navigator.userAgent) ? navigator.userAgent : '';
    var name = 'Smart TV';
    if (window.webOS || window.PalmSystem || /Web0S|webOS/i.test(ua)) {
      var lgModel = '', lgSdk = '';
      try {
        var raw = window.PalmSystem && window.PalmSystem.deviceInfo;
        var info = typeof raw === 'string' ? JSON.parse(raw) : raw;
        if (info && info.modelName) lgModel = String(info.modelName);
        if (info && info.sdkVersion) lgSdk = String(info.sdkVersion);
      } catch (e) {}
      name = 'LG TV' + (lgModel ? ' ' + lgModel : '') + (lgSdk ? ' (webOS ' + lgSdk + ')' : ' (webOS)');
    } else if (window.tizen || /Tizen/i.test(ua)) {
      var smModel = '';
      try {
        var pi = window.webapis && window.webapis.productinfo;
        smModel = String((pi && (pi.getRealModel ? pi.getRealModel() : (pi.getModel ? pi.getModel() : ''))) || '');
      } catch (e) {}
      var tv = /Tizen (\d+(?:\.\d+)?)/.exec(ua);
      name = 'Samsung TV' + (smModel ? ' ' + smModel : '') + (tv ? ' (Tizen ' + tv[1] + ')' : '');
    } else if (/Android/i.test(ua)) {
      var am = /Android ([\d.]+)([^)]*)\)/.exec(ua);
      var aModel = '';
      if (am && am[2]) {
        var segs = am[2].split(';');
        for (var i = 0; i < segs.length; i++) {
          var s = segs[i].replace(/\s*Build\/.*$/, '').replace(/^\s+|\s+$/g, '');
          if (s && !/^(wv|K|U|[a-z]{2}[-_][A-Za-z]{2})$/.test(s)) { aModel = s; break; }
        }
      }
      name = (aModel ? aModel + ' ' : '') + '(Android' + (am && am[1] ? ' ' + am[1].split('.')[0] : '') + ')';
    }
    var cm = /Chrome\/(\d+)/.exec(ua);
    var wm = /AppleWebKit\/(\d+)/.exec(ua);
    var chromeVer = cm ? parseInt(cm[1], 10) : 0;
    var eng = chromeVer ? ('Chrome ' + chromeVer) : (wm ? ('WebKit ' + wm[1]) : 'TV Browser');
    return { name: name, eng: eng, chromeVer: chromeVer };
  }
  var DEV = detectDevice();

  // Inject pure-CSS animations with -webkit- prefixes for Chrome 38 / old WebKit
  (function injectStyle() {
    if (document.getElementById('jl-boot-css')) return;
    var css = ''
      + '@-webkit-keyframes jlBootSpin{0%{-webkit-transform:rotate(0deg)}100%{-webkit-transform:rotate(360deg)}}'
      + '@keyframes jlBootSpin{0%{transform:rotate(0deg)}100%{transform:rotate(360deg)}}'
      + '@-webkit-keyframes jlBootPulse{0%{-webkit-transform:scale(0.92);opacity:0.85}100%{-webkit-transform:scale(1.45);opacity:0}}'
      + '@keyframes jlBootPulse{0%{transform:scale(0.92);opacity:0.85}100%{transform:scale(1.45);opacity:0}}'
      + '@-webkit-keyframes jlBootIn{0%{opacity:0;-webkit-transform:translateY(18px) scale(0.96)}100%{opacity:1;-webkit-transform:translateY(0) scale(1)}}'
      + '@keyframes jlBootIn{0%{opacity:0;transform:translateY(18px) scale(0.96)}100%{opacity:1;transform:translateY(0) scale(1)}}'
      + '#jl-boot-screen{position:fixed;top:0;right:0;bottom:0;left:0;z-index:99999;background:#07070a;color:#fff;'
      + 'display:-webkit-box;display:-webkit-flex;display:flex;-webkit-box-align:center;-webkit-align-items:center;align-items:center;'
      + '-webkit-box-pack:center;-webkit-justify-content:center;justify-content:center;padding:32px;'
      + 'font-family:"Hind Siliguri",sans-serif;text-align:center;box-sizing:border-box}'
      + '#jl-boot-card{width:100%;max-width:540px;background:#111118;border:1px solid rgba(255,255,255,0.12);'
      + 'border-radius:24px;padding:32px 28px;box-shadow:0 24px 64px rgba(0,0,0,0.65);'
      + '-webkit-animation:jlBootIn 0.45s ease-out both;animation:jlBootIn 0.45s ease-out both}'
      + '.jl-boot-ring{position:relative;width:68px;height:68px;margin:0 auto 20px auto}'
      + '.jl-boot-ring-p{position:absolute;top:0;right:0;bottom:0;left:0;border-radius:50%;border:2px solid rgba(229,9,20,0.65);'
      + '-webkit-animation:jlBootPulse 1.7s ease-out infinite;animation:jlBootPulse 1.7s ease-out infinite}'
      + '.jl-boot-ring-s{position:absolute;top:6px;right:6px;bottom:6px;left:6px;border-radius:50%;'
      + 'border:3px solid rgba(255,255,255,0.12);border-top-color:#e50914;'
      + '-webkit-animation:jlBootSpin 0.95s linear infinite;animation:jlBootSpin 0.95s linear infinite}'
      + '.jl-boot-btn{display:inline-block;margin-top:22px;padding:13px 28px;border-radius:14px;border:none;'
      + 'background:#e50914;color:#fff;font-size:16px;font-weight:700;cursor:pointer;outline:none;'
      + 'box-shadow:0 0 0 3px rgba(255,255,255,0.35)}';
    var st = document.createElement('style');
    st.id = 'jl-boot-css';
    st.type = 'text/css';
    st.appendChild(document.createTextNode(css));
    document.head.appendChild(st);
  })();

  function isMounted() {
    if (window.__janalaReady) return true;
    var root = document.getElementById('root');
    if (!root || !root.children.length) return false;
    // ignore our own boot screen inside #root
    return !(root.children.length === 1 && root.children[0].id === 'jl-boot-screen');
  }

  function showLoading(ver) {
    var root = document.getElementById('root');
    if (!root || isMounted()) return;
    root.innerHTML = ''
      + '<div id="jl-boot-screen">'
      +   '<div style="text-align:center;-webkit-animation:jlBootIn 0.35s ease-out both;animation:jlBootIn 0.35s ease-out both">'
      +     '<div class="jl-boot-ring"><div class="jl-boot-ring-p"></div><div class="jl-boot-ring-s"></div></div>'
      +     '<div style="font-size:20px;font-weight:700;color:#fff;letter-spacing:0.2px">জানালা চালু হচ্ছে...</div>'
      +     '<div style="margin-top:8px;font-size:13px;color:#9ca3af">' + esc(DEV.name + ' • ' + DEV.eng + (ver ? ' • v' + ver : '')) + '</div>'
      +   '</div>'
      + '</div>';
  }

  var errorShown = false;
  function showError(reason, detail) {
    if (errorShown || isMounted()) return;
    errorShown = true;
    var root = document.getElementById('root');
    if (!root) return;
    var dStr = String(detail || '');
    var isSyntax = /SyntaxError|Unexpected token|Unexpected identifier/i.test(dStr) || (DEV.chromeVer > 0 && DEV.chromeVer < 38);
    var isNet = /network|load|script|failed to fetch|timeout/i.test(reason + ' ' + dStr);

    var title = 'জানালা চালু হতে সমস্যা হয়েছে';
    var body = 'অ্যাপটি লোড হতে স্বাভাবিকের চেয়ে বেশি সময় নিচ্ছে বা অপ্রত্যাশিত ত্রুটি ঘটেছে। নিচের বাটনে চাপ দিয়ে আবার চেষ্টা করুন।';
    if (isSyntax) {
      title = 'এই টিভিতে অ্যাপটি চালু করা যাচ্ছে না';
      body = 'আপনার টিভির বিল্ট-ইন ব্রাউজার ইঞ্জিনটি (' + DEV.eng + ') বেশ পুরোনো হওয়ায় অ্যাপের স্ক্রিপ্ট চলতে পারেনি। নতুন আপডেট ইনস্টল করে আবার চেষ্টা করুন।';
    } else if (isNet) {
      title = 'অ্যাপের ফাইল লোড হতে পারেনি';
      body = 'টিভির স্টোরেজ বা ইন্টারনেট সংযোগে সমস্যা হয়েছে। ওয়াই-ফাই চেক করে নিচের বাটনে চাপ দিন।';
    }

    var ver = (window.__janalaTv && window.__janalaTv.running) || LOCAL.v;
    root.innerHTML = ''
      + '<div id="jl-boot-screen">'
      +   '<div id="jl-boot-card">'
      +     '<div class="jl-boot-ring">'
      +       '<div class="jl-boot-ring-p"></div>'
      +       '<div style="position:absolute;top:6px;right:6px;bottom:6px;left:6px;border-radius:50%;background:rgba(229,9,20,0.16);border:1px solid rgba(229,9,20,0.5);line-height:56px;font-size:28px;font-weight:800;color:#ff4d57">!</div>'
      +     '</div>'
      +     '<div style="font-size:22px;font-weight:700;color:#fff;line-height:1.35">' + esc(title) + '</div>'
      +     '<div style="margin-top:10px;font-size:15px;color:#c4c4d0;line-height:1.6">' + esc(body) + '</div>'
      +     '<div style="margin-top:18px;padding:12px 14px;border-radius:12px;background:rgba(255,255,255,0.05);border:1px solid rgba(255,255,255,0.09);text-align:left;font-size:12px;color:#a1a1b5;word-break:break-word">'
      +       '<div style="color:#e4e4e7;font-weight:600">ডিভাইস মডেল: ' + esc(DEV.name + ' (' + DEV.eng + ') • v' + ver) + '</div>'
      +       '<div style="margin-top:4px;color:#fca5a5">ত্রুটি: ' + esc((reason || 'Boot failed') + (dStr ? ' — ' + dStr.slice(0, 140) : '')) + '</div>'
      +     '</div>'
      +     '<button id="jl-boot-retry" class="jl-boot-btn" type="button">আবার চেষ্টা করুন</button>'
      +   '</div>'
      + '</div>';

    var btn = document.getElementById('jl-boot-retry');
    function retry() {
      set(KEY, 'null');
      location.reload();
    }
    if (btn) {
      btn.onclick = retry;
      try { btn.focus(); } catch (e) {}
    }
    window.addEventListener('keydown', function (ev) {
      var code = ev.keyCode || ev.which;
      if (code === 13 || code === 32) retry();
    });
  }

  var lastErr = '';
  window.addEventListener('error', function (ev) {
    if (!isMounted()) {
      var m = (ev && ev.message) ? ev.message : 'Script error';
      lastErr = m;
    }
  });

  var saved = null;
  try { saved = JSON.parse(get(KEY) || 'null'); } catch (e) {}
  var bad = get(BAD);
  var use = saved && saved.v && saved.v !== bad && newer(saved.v, LOCAL.v) ? saved : null;
  window.__janalaTv = { local: LOCAL.v, running: use ? use.v : LOCAL.v, remote: !!use };
  showLoading(window.__janalaTv.running);

  function add(tag, attrs, done, fail) {
    var el = document.createElement(tag);
    for (var k in attrs) el.setAttribute(k, attrs[k]);
    if (done) el.onload = done;
    if (fail) el.onerror = fail;
    (tag === 'link' ? document.head : document.body).appendChild(el);
    return el;
  }

  var started = false;
  function joinAsset(base, p) {
    var clean = String(p || '').replace(/^\.\//, '');
    return base ? (base + clean) : ('./' + clean);
  }
  function start(m, base, onFail) {
    var css = add('link', { rel: 'stylesheet', href: joinAsset(base, m.css) });
    add('script', { src: joinAsset(base, m.poly) }, function () {
      if (started) return;
      started = true;
      try {
        var p = window.System && System.import(joinAsset(base, m.entry));
        if (!p) {
          onFail && onFail('SystemJS পাওয়া যায়নি', lastErr);
        } else if (p['catch']) {
          p['catch'](function (e) {
            var msg = (e && (e.message || String(e))) || lastErr;
            onFail && onFail('স্ক্রিপ্ট চালু হতে ব্যর্থ', msg);
          });
        }
      } catch (e) {
        onFail && onFail('স্ক্রিপ্ট এরর', e && e.message ? e.message : String(e));
      }
    }, function () {
      css.parentNode && css.parentNode.removeChild(css);
      onFail && onFail('লোডার স্ক্রিপ্ট পাওয়া যায়নি', joinAsset(base, m.poly));
    });
  }

  function local() {
    started = false;
    window.__janalaTv.running = LOCAL.v;
    window.__janalaTv.remote = false;
    showLoading(LOCAL.v);
    start(LOCAL, '', function (reason, detail) {
      showError(reason, detail || lastErr);
    });
    setTimeout(function () {
      if (!isMounted()) showError('লোড টাইমআউট', lastErr || 'অ্যাপটি ২০ সেকেন্ডেও চালু হয়নি');
    }, 22000);
  }

  var givingUp = false;
  function giveUp() {
    if (givingUp || isMounted()) return;
    givingUp = true;
    // If a newer release replaced this version's hashed files on the server, switch straight to
    // the fresh manifest instead of falsely marking use.v bad and falling back to an old local copy.
    var done = false;
    function fallback() {
      if (done) return;
      done = true;
      if (use && use.v) set(BAD, use.v);
      location.reload();
    }
    try {
      var x = new XMLHttpRequest();
      x.open('GET', BASE + 'tv.json?t=' + Date.now(), true);
      x.timeout = 6000;
      x.onload = function () {
        if (done) return;
        if (x.status === 200) {
          var m = null;
          try { m = JSON.parse(x.responseText); } catch (e) {}
          if (m && m.v && m.poly && m.entry && m.css && m.v !== (use && use.v) && m.v !== get(BAD) && newer(m.v, LOCAL.v)) {
            done = true;
            set(KEY, JSON.stringify(m));
            location.reload();
            return;
          }
        }
        fallback();
      };
      x.onerror = fallback;
      x.ontimeout = fallback;
      x.send();
      setTimeout(fallback, 6500);
    } catch (e) {
      fallback();
    }
  }

  if (use) {
    start(use, BASE, function () { if (!started) local(); else giveUp(); });
    // it must draw the app within 25 s, or it's marked bad
    setTimeout(function () {
      if (!isMounted()) giveUp();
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
