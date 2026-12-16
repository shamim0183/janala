/// Self-contained, Safari-native iPhone/iPad/Browser Janala Web UI served over local Wi-Fi.
/// Zero external CDN requests (works even offline on BDIX-only Wi-Fi).
library;

const String kWifiHubHtml = r'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover" />
<meta name="apple-mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
<meta name="apple-mobile-web-app-title" content="Janala" />
<meta name="theme-color" content="#07070a" />
<title>Janala — Wi-Fi Player</title>
<style>
  *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
  :root{--bg:#07070a;--s1:#101016;--s2:#171720;--s3:#23232f;--accent:#e50914;--amber:#fbbf24;--green:#22c55e;--txt:#f8fafc;--mut:#94a3b8}
  html,body{margin:0;padding:0;background:var(--bg);color:var(--txt);font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;min-height:100%;overscroll-behavior:none}
  body{padding-bottom:calc(74px + env(safe-area-inset-bottom))}
  header{position:sticky;top:0;z-index:20;background:rgba(7,7,10,.92);-webkit-backdrop-filter:blur(14px);backdrop-filter:blur(14px);padding:calc(10px + env(safe-area-inset-top)) 14px 10px;border-bottom:1px solid #ffffff12;display:flex;align-items:center;justify-content:space-between;gap:10px}
  .brand{display:flex;align-items:center;gap:8px;font-weight:900;font-size:18px;letter-spacing:-.3px}
  .brand .dot{width:10px;height:10px;border-radius:50%;background:var(--accent);box-shadow:0 0 10px var(--accent)}
  .pill{font-size:11px;font-weight:700;padding:4px 9px;border-radius:99px;background:#22c55e1f;color:#4ade80;border:1px solid #22c55e40}
  .langBtn{background:var(--s2);color:var(--txt);border:1px solid #ffffff1c;border-radius:10px;padding:5px 10px;font-size:12px;font-weight:700;cursor:pointer}
  main{max-width:1100px;margin:0 auto;padding:12px 14px 24px}
  .rowTitle{font-size:16px;font-weight:800;margin:18px 0 10px;display:flex;align-items:center;justify-content:space-between}
  .strip{display:flex;gap:10px;overflow-x:auto;padding-bottom:6px;-webkit-overflow-scrolling:touch;scrollbar-width:none}
  .strip::-webkit-scrollbar{display:none}
  .card{flex:0 0 122px;background:var(--s2);border-radius:12px;overflow:hidden;border:1px solid #ffffff12;cursor:pointer;position:relative}
  @media(min-width:640px){.card{flex:0 0 148px}}
  .poster{width:100%;aspect-ratio:2/3;background:linear-gradient(145deg,#1d1d29,#0b0b12);display:flex;align-items:center;justify-content:center;overflow:hidden;position:relative}
  .poster img{width:100%;height:100%;object-fit:cover;display:block}
  .qtag{position:absolute;top:6px;left:6px;background:rgba(0,0,0,.76);color:#fff;font-size:10px;font-weight:800;padding:2px 6px;border-radius:6px}
  .cmeta{padding:7px 8px}
  .cname{font-size:12.5px;font-weight:700;line-height:1.25;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
  .csub{font-size:11px;color:var(--mut);margin-top:2px}
  .grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(122px,1fr));gap:10px}
  @media(min-width:640px){.grid{grid-template-columns:repeat(auto-fill,minmax(150px,1fr))}}
  .grid .card{flex:none}
  .searchBar{display:flex;gap:8px;margin-bottom:14px}
  .searchBar input{flex:1;background:var(--s2);border:1.5px solid #ffffff20;border-radius:12px;padding:11px 14px;color:var(--txt);font-size:15px;outline:none}
  .searchBar input:focus{border-color:var(--accent)}
  .chips{display:flex;gap:7px;overflow-x:auto;padding-bottom:10px;scrollbar-width:none}
  .chips::-webkit-scrollbar{display:none}
  .chip{flex:none;background:var(--s2);color:#cbd5e1;border:1px solid #ffffff18;border-radius:99px;padding:6px 13px;font-size:12.5px;font-weight:700;cursor:pointer}
  .chip.on{background:var(--accent);color:#fff;border-color:var(--accent)}
  .chGrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(155px,1fr));gap:9px}
  .chCard{background:var(--s2);border:1px solid #ffffff14;border-radius:12px;padding:10px;display:flex;align-items:center;gap:10px;cursor:pointer}
  .chCard.on{border-color:var(--accent);background:#e5091420}
  .chLogo{width:40px;height:40px;border-radius:10px;background:var(--s3);display:flex;align-items:center;justify-content:center;font-weight:800;font-size:13px;overflow:hidden;flex:none}
  .chLogo img{width:100%;height:100%;object-fit:contain;padding:3px}
  .playerBox{background:#000;border-radius:14px;overflow:hidden;margin-bottom:12px;border:1px solid #ffffff1a;position:relative}
  video{width:100%;max-height:56vh;display:block;background:#000}
  .btnRow{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0}
  .btn{background:var(--s3);color:#fff;border:1px solid #ffffff1c;border-radius:11px;padding:9px 14px;font-size:13px;font-weight:700;cursor:pointer;text-decoration:none;display:inline-flex;align-items:center;gap:6px}
  .btn.pri{background:var(--accent);border-color:var(--accent)}
  .btn.vlc{background:#f97316;border-color:#f97316;color:#fff}
  .modal{position:fixed;inset:0;z-index:40;background:rgba(7,7,10,.96);overflow-y:auto;padding:calc(12px + env(safe-area-inset-top)) 14px calc(30px + env(safe-area-inset-bottom));display:none}
  .modal.open{display:block}
  .modalIn{max-width:860px;margin:0 auto}
  .epItem{background:var(--s2);border:1px solid #ffffff14;border-radius:12px;padding:10px 12px;margin-bottom:8px;display:flex;align-items:center;justify-content:space-between;gap:10px;cursor:pointer}
  .epItem.on{border-color:var(--accent);background:#e5091418}
  nav{position:fixed;bottom:0;left:0;right:0;z-index:30;background:rgba(16,16,22,.96);-webkit-backdrop-filter:blur(16px);backdrop-filter:blur(16px);border-top:1px solid #ffffff14;display:grid;grid-template-columns:repeat(3,1fr);padding:6px 8px calc(6px + env(safe-area-inset-bottom))}
  nav button{background:none;border:0;color:var(--mut);font-size:11.5px;font-weight:700;display:flex;flex-direction:column;align-items:center;gap:3px;padding:6px;border-radius:12px;cursor:pointer}
  nav button.on{color:#fff;background:var(--accent)}
  .seeAll{font-size:13px;font-weight:700;color:#34D399;cursor:pointer;padding:4px 2px}
  .empty{text-align:center;color:var(--mut);padding:38px 16px;font-size:14px}
  .tip{background:var(--s1);border:1px solid #fbbf2435;border-radius:12px;padding:10px 12px;font-size:12px;color:#e2e8f0;line-height:1.5;margin-top:8px}
  .toast{position:fixed;bottom:84px;left:50%;transform:translateX(-50%);background:#1e293b;color:#fff;padding:8px 14px;border-radius:99px;font-size:12.5px;font-weight:700;z-index:60;display:none;box-shadow:0 8px 24px rgba(0,0,0,.5)}
</style>
</head>
<body>
<header>
  <div class="brand"><span class="dot"></span><span id="hBrand">Janala</span><span class="pill" id="hStat">Wi-Fi Hub</span></div>
  <button class="langBtn" id="langBtn" onclick="toggleLang()">বাংলা</button>
</header>
<main id="app"><div class="empty">Loading library…</div></main>
<nav>
  <button id="t-home" class="on" onclick="go('home')"><span>🏠</span><span id="l-home">Home</span></button>
  <button id="t-live" onclick="go('live')"><span>📺</span><span id="l-live">Live TV</span></button>
  <button id="t-search" onclick="go('search')"><span>🔍</span><span id="l-search">Search</span></button>
</nav>

<div class="modal" id="modal">
  <div class="modalIn">
    <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;margin-bottom:12px">
      <button class="btn" onclick="closeModal()" id="mBack">← Back</button>
      <div style="font-weight:800;font-size:15px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap" id="mHead"></div>
    </div>
    <div id="mBody"></div>
  </div>
</div>
<div class="toast" id="toast"></div>

<script>
var S={tab:'home',lang:localStorage.getItem('jh:lang')||'en',home:null,live:null,liveCat:'All',liveQ:'',playingCh:null,searchQ:'',searchRes:[]};
function L(e,b){return S.lang==='bn'?b:e}
function esc(s){return String(s==null?'':s).replace(/[&<>"']/g,function(c){return{'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]})}
function toast(m){var el=document.getElementById('toast');el.textContent=m;el.style.display='block';clearTimeout(window._tt);window._tt=setTimeout(function(){el.style.display='none'},2400)}
function absUrl(p){return location.origin+p}
function vlcLink(u){var full=absUrl(u);return 'vlc-x-callback://x-callback-url/stream?url='+encodeURIComponent(full)}
function copyUrl(u){var full=absUrl(u);if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(full).then(function(){toast(L('Stream link copied ✓','লিংক কপি হয়েছে ✓'))}).catch(function(){prompt('Copy link:',full)})}else{prompt('Copy link:',full)}}
function toggleLang(){S.lang=S.lang==='bn'?'en':'bn';localStorage.setItem('jh:lang',S.lang);updateNav();render()}
function updateNav(){
  document.getElementById('langBtn').textContent=S.lang==='bn'?'English':'বাংলা';
  document.getElementById('hBrand').textContent=L('Janala','জানালা');
  document.getElementById('l-home').textContent=L('Home','হোম');
  document.getElementById('l-live').textContent=L('Live TV','লাইভ টিভি');
  document.getElementById('l-search').textContent=L('Search','খুঁজুন');
  document.getElementById('mBack').textContent=L('← Back','← ফিরুন');
  ['home','live','search'].forEach(function(k){document.getElementById('t-'+k).classList.toggle('on',S.tab===k)});
}
function go(tab){S.tab=tab;updateNav();render();if(tab==='home'&&!S.home)loadHome();if(tab==='live'&&!S.live)loadLive();}

async function loadHome(){
  try{
    var r=await fetch('/api/home'); S.home=await r.json();
    document.getElementById('hStat').textContent=L((S.home.total||0)+' titles',(S.home.total||0)+' টি মুভি/সিরিজ');
    render();
  }catch(e){document.getElementById('app').innerHTML='<div class="empty">'+L('Could not load library. Keep Janala Next open on the host device.','লাইব্রেরি লোড হয়নি। হোস্ট ফোনে Janala Next খোলা রাখুন।')+'</div>'}
}

async function loadLive(){
  try{var r=await fetch('/api/live');S.live=await r.json();render();}
  catch(e){document.getElementById('app').innerHTML='<div class="empty">'+L('Could not load Live TV.','লাইভ টিভি লোড হয়নি।')+'</div>'}
}

var _st=null;
function onSearchInput(v){
  S.searchQ=v; clearTimeout(_st);
  if(!v.trim()){S.searchRes=[];renderSearchResults();return}
  _st=setTimeout(async function(){
    try{var r=await fetch('/api/search?q='+encodeURIComponent(v.trim()));var j=await r.json();S.searchRes=j.items||[];renderSearchResults()}catch(e){}
  },220);
}

function cardHtml(it){
  return '<div class="card" onclick="openTitle(\''+esc(it.key)+'\')">'+
    '<div class="poster">'+(it.img?'<img loading="lazy" src="'+esc(it.img)+'" alt="">':'<span style="font-size:26px;opacity:.4">🎬</span>')+(it.q?'<span class="qtag">'+esc(it.q)+'</span>':'')+'</div>'+
    '<div class="cmeta"><div class="cname">'+esc(it.name)+'</div><div class="csub">'+(it.year?esc(it.year)+' · ':'')+(it.type==='series'?L('Series','সিরিজ'):L('Movie','মুভি'))+'</div></div></div>';
}

// "See all": the whole row as a grid, 60 more each time
async function openRow(id,title){
  S.tab='row';S.row={id:id,title:title,items:[],total:0,busy:true};updateNav();render();window.scrollTo(0,0);
  await moreRow();
}
async function moreRow(){
  var R=S.row;if(!R)return;R.busy=true;
  try{var r=await fetch('/api/row?id='+encodeURIComponent(R.id)+'&skip='+R.items.length);var j=await r.json();R.items=R.items.concat(j.items||[]);R.total=j.total||R.items.length;}catch(e){}
  R.busy=false;if(S.tab==='row')render();
}
function render(){
  var app=document.getElementById('app');
  if(S.tab==='home'){
    if(!S.home){app.innerHTML='<div class="empty">'+L('Loading library…','লাইব্রেরি লোড হচ্ছে…')+'</div>';return}
    var rows=S.home.rows||[];
    if(!rows.length){app.innerHTML='<div class="empty">'+L('No titles scanned yet on host device. Wait a moment and refresh.','হোস্ট ফোনে এখনো স্ক্যান শেষ হয়নি। একটু পর রিফ্রেশ করুন।')+'</div>';return}
    app.innerHTML=rows.map(function(row){
      return '<div class="rowTitle"><span>'+esc(S.lang==='bn'?row.bn:row.en)+'</span><span class="seeAll" onclick="openRow(\''+esc(row.id)+'\',\''+esc(S.lang==='bn'?row.bn:row.en)+'\')">'+L('See all ›','সব দেখুন ›')+'</span></div>'+
        '<div class="strip">'+row.items.map(cardHtml).join('')+'</div>';
    }).join('');
    return;
  }
  if(S.tab==='row'){
    var R=S.row||{items:[],total:0};
    app.innerHTML='<div class="rowTitle"><span class="seeAll" onclick="go(\'home\')">‹ '+L('Home','হোম')+'</span><span>'+esc(R.title||'')+'</span><span style="font-size:12px;color:var(--mut)">'+R.items.length+' / '+R.total+'</span></div>'+
      (R.items.length?'<div class="grid">'+R.items.map(cardHtml).join('')+'</div>':'<div class="empty">'+L('Loading…','লোড হচ্ছে…')+'</div>')+
      (R.items.length<R.total?'<div style="text-align:center;padding:18px"><button class="langBtn" onclick="moreRow()">'+(R.busy?L('Loading…','লোড হচ্ছে…'):L('Load more','আরও দেখুন'))+'</button></div>':'');
    return;
  }
  if(S.tab==='live'){
    if(!S.live){app.innerHTML='<div class="empty">'+L('Loading Live TV…','লাইভ টিভি লোড হচ্ছে…')+'</div>';return}
    var chs=S.live.channels||[];
    var cats=['All'].concat(S.live.categories||[]);
    var filtered=chs.filter(function(c){
      if(S.liveCat!=='All'&&(c.cat||'Other')!==S.liveCat)return false;
      if(S.liveQ&&c.name.toLowerCase().indexOf(S.liveQ.toLowerCase())<0)return false;
      return true;
    });
    var playerHtml='';
    if(S.playingCh){
      playerHtml='<div class="playerBox"><video id="liveVid" controls autoplay playsinline webkit-playsinline src="'+esc(S.playingCh.url)+'"></video></div>'+
        '<div style="display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px;margin-bottom:12px">'+
        '<div><b>'+esc(S.playingCh.name)+'</b></div>'+
        '<div style="display:flex;gap:8px"><a class="btn vlc" href="'+esc(vlcLink(S.playingCh.url))+'">▶ '+L('Open in VLC','VLC-তে চালান')+'</a><button class="btn" onclick="copyUrl(\''+esc(S.playingCh.url)+'\')">'+L('Copy Link','লিংক কপি')+'</button></div></div>';
    }
    app.innerHTML=playerHtml+
      '<div class="searchBar"><input value="'+esc(S.liveQ)+'" oninput="S.liveQ=this.value;render()" placeholder="'+L('Search channel…','চ্যানেল খুঁজুন…')+'" /></div>'+
      '<div class="chips">'+cats.map(function(c){return '<button class="chip '+(S.liveCat===c?'on':'')+'" onclick="S.liveCat=\''+esc(c)+'\';render()">'+esc(c)+'</button>'}).join('')+'</div>'+
      (filtered.length?'<div class="chGrid">'+filtered.slice(0,180).map(function(c){
        return '<div class="chCard '+(S.playingCh&&S.playingCh.id===c.id?'on':'')+'" onclick="playChannel(\''+esc(c.id)+'\',\''+esc(c.name)+'\')">'+
          '<div class="chLogo">'+(c.logo?'<img loading="lazy" src="'+esc(c.logo)+'" alt="">':esc(c.name.slice(0,2).toUpperCase()))+'</div>'+
          '<div style="min-width:0"><div style="font-size:13px;font-weight:700;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">'+esc(c.name)+'</div><div style="font-size:11px;color:var(--mut)">'+esc(c.cat||'Live')+'</div></div></div>';
      }).join('')+'</div>':'<div class="empty">'+L('No channels found.','কোনো চ্যানেল পাওয়া যায়নি।')+'</div>');
    return;
  }
  if(S.tab==='search'){
    app.innerHTML='<div class="searchBar"><input id="sInp" autofocus value="'+esc(S.searchQ)+'" oninput="onSearchInput(this.value)" placeholder="'+L('Search movies, series, Bangla, Hindi, Anime…','মুভি, সিরিজ, বাংলা, হিন্দি, অ্যানিমে খুঁজুন…')+'" /></div><div id="sOut"></div>';
    renderSearchResults();
  }
}

function renderSearchResults(){
  var el=document.getElementById('sOut'); if(!el)return;
  if(!S.searchQ.trim()){el.innerHTML='<div class="empty">'+L('Type a movie or series name to search your BDIX library.','মুভি বা সিরিজের নাম লিখুন।')+'</div>';return}
  if(!S.searchRes.length){el.innerHTML='<div class="empty">'+L('No matches found.','কিছু পাওয়া যায়নি।')+'</div>';return}
  el.innerHTML='<div class="grid">'+S.searchRes.map(cardHtml).join('')+'</div>';
}

async function playChannel(id,name){
  toast(L('Starting '+name+'…',name+' চালু হচ্ছে…'));
  try{
    var r=await fetch('/api/channel?id='+encodeURIComponent(id));
    var j=await r.json();
    if(!j.url){toast(L('Channel unavailable','চ্যানেল চালু হয়নি'));return}
    S.playingCh={id:id,name:name,url:j.url};
    render();
    window.scrollTo({top:0,behavior:'smooth'});
  }catch(e){toast(L('Channel failed','চ্যানেল প্লে হয়নি'))}
}

var _curTitle=null,_curSeason=1,_curStream=null;
async function openTitle(key){
  var m=document.getElementById('modal'); m.classList.add('open');
  document.getElementById('mHead').textContent=L('Loading…','লোড হচ্ছে…');
  document.getElementById('mBody').innerHTML='<div class="empty">'+L('Checking BDIX servers…','BDIX সার্ভার চেক হচ্ছে…')+'</div>';
  try{
    var r=await fetch('/api/title?k='+encodeURIComponent(key));
    _curTitle=await r.json(); _curStream=null;
    if(_curTitle.episodes&&_curTitle.episodes.length)_curSeason=_curTitle.episodes[0].s;
    renderModal();
  }catch(e){document.getElementById('mBody').innerHTML='<div class="empty">'+L('Could not load this title.','লোড করা যায়নি।')+'</div>'}
}
function closeModal(){
  var v=document.getElementById('mVid'); if(v){try{v.pause();v.src=''}catch(e){}}
  document.getElementById('modal').classList.remove('open');
}
function playStream(url,label){_curStream={url:url,label:label};renderModal();window.scrollTo(0,0)}

function renderModal(){
  var t=_curTitle; if(!t)return;
  document.getElementById('mHead').textContent=t.name||'';
  var html='';
  if(_curStream){
    html+='<div class="playerBox"><video id="mVid" controls autoplay playsinline webkit-playsinline src="'+esc(_curStream.url)+'"></video></div>'+
      '<div class="btnRow">'+
      '<a class="btn vlc" href="'+esc(vlcLink(_curStream.url))+'">▶ '+L('Open in VLC (best for MKV)','VLC-তে চালান (MKV-র জন্য সেরা)')+'</a>'+
      '<button class="btn" onclick="copyUrl(\''+esc(_curStream.url)+'\')">📋 '+L('Copy Stream Link','লিংক কপি')+'</button></div>'+
      '<div class="tip">'+L('iPhone tip: MP4 plays right here in Safari. If an MKV file has no sound or black screen, tap "Open in VLC" (free VLC for Mobile app).','iPhone টিপস: MP4 এখানেই Safari-তে চলবে। MKV ফাইলে সাউন্ড বা ছবি না এলে "VLC-তে চালান" চাপুন (ফ্রি VLC for Mobile অ্যাপ)।')+'</div>';
  }
  html+='<div style="display:flex;gap:14px;margin:12px 0;align-items:flex-start">'+
    (t.img?'<img src="'+esc(t.img)+'" style="width:96px;border-radius:12px;flex:none">':'')+
    '<div style="min-width:0"><h2 style="margin:0 0 6px;font-size:20px">'+esc(t.name)+'</h2>'+
    '<div style="font-size:12.5px;color:var(--mut);margin-bottom:8px">'+(t.year?esc(t.year)+' · ':'')+(t.rating?'★ '+esc(t.rating)+' · ':'')+(t.runtime?esc(t.runtime):'')+'</div>'+
    (t.overview?'<p style="margin:0;font-size:13px;color:#cbd5e1;line-height:1.5">'+esc(t.overview)+'</p>':'')+'</div></div>';

  var eps=t.episodes||[];
  if(eps.length){
    var seasons=[]; eps.forEach(function(e){if(seasons.indexOf(e.s)<0)seasons.push(e.s)});
    html+='<div class="chips" style="margin-top:12px">'+seasons.map(function(sn){return '<button class="chip '+(_curSeason===sn?'on':'')+'" onclick="_curSeason='+sn+';renderModal()">'+L('Season '+sn,'সিজন '+sn)+'</button>'}).join('')+'</div>';
    html+=eps.filter(function(e){return e.s===_curSeason}).map(function(e){
      var f=e.files&&e.files[0]; if(!f)return '';
      var on=_curStream&&_curStream.url===f.url;
      return '<div class="epItem '+(on?'on':'')+'" onclick="playStream(\''+esc(f.url)+'\',\'S'+e.s+' E'+e.e+'\')">'+
        '<div><b>'+L('Episode '+e.e,'পর্ব '+e.e)+'</b>'+(e.title?' <span style="color:var(--mut);font-size:12.5px">· '+esc(e.title)+'</span>':'')+'<div style="font-size:11px;color:var(--mut)">'+esc(f.label)+'</div></div>'+
        '<div style="display:flex;gap:6px" onclick="event.stopPropagation()">'+
        '<button class="btn pri" style="padding:6px 10px;font-size:12px" onclick="playStream(\''+esc(f.url)+'\',\'S'+e.s+' E'+e.e+'\')">▶</button>'+
        '<a class="btn vlc" style="padding:6px 10px;font-size:12px" href="'+esc(vlcLink(f.url))+'">VLC</a></div></div>';
    }).join('');
  } else {
    var files=t.files||[];
    if(!files.length){html+='<div class="empty">'+L('No playable copies found right now.','এই মুহূর্তে কোনো প্লেয়েবল ফাইল পাওয়া যায়নি।')+'</div>'}
    else{
      html+='<div class="rowTitle"><span>'+L('Playable copies','প্লেয়েবল কপি')+'</span></div>'+
        files.map(function(f){
          var on=_curStream&&_curStream.url===f.url;
          return '<div class="epItem '+(on?'on':'')+'" onclick="playStream(\''+esc(f.url)+'\',\''+esc(f.label)+'\')">'+
            '<div style="min-width:0"><b style="font-size:13.5px">'+esc(f.label)+'</b><div style="font-size:11.5px;color:var(--mut);overflow:hidden;text-overflow:ellipsis;white-space:nowrap">'+esc(f.name)+'</div></div>'+
            '<div style="display:flex;gap:6px;flex:none" onclick="event.stopPropagation()">'+
            '<button class="btn pri" style="padding:7px 11px;font-size:12px" onclick="playStream(\''+esc(f.url)+'\',\''+esc(f.label)+'\')">▶ '+L('Play','চালান')+'</button>'+
            '<a class="btn vlc" style="padding:7px 10px;font-size:12px" href="'+esc(vlcLink(f.url))+'">VLC</a></div></div>';
        }).join('');
    }
  }
  document.getElementById('mBody').innerHTML=html;
}

updateNav();
loadHome();
</script>
</body>
</html>
''';
