// boot-guard.js | 안전망(일반 스크립트): 앱 본체(js/app.js)가 못 열리는 환경(카톡 등 앱 안 브라우저, 오래된 브라우저)에서
//   시작 화면에서 영원히 멈추는 대신 안내 문구 + "다른 브라우저로 열기" 버튼을 보여 줍니다.
//   * 일부러 아주 단순한 옛 문법(var, function)만 사용 — 오래된 브라우저에서도 이 파일은 실행되어야 하기 때문.
(function () {
  // 카톡 등에서 주소를 http:// 로 받아 열면 앱 코드가 막혀 시작 화면에서 멈춥니다 → 곧바로 https:// 로 바꿔 다시 엽니다.
  if (location.protocol === 'http:' && location.hostname !== 'localhost' && location.hostname !== '127.0.0.1') {
    location.replace('https://' + location.host + location.pathname + location.search + location.hash);
    return;
  }
  var lastError = '';
  function remember(msg) { if (!lastError && msg) lastError = String(msg).slice(0, 160); }
  window.addEventListener('error', function (e) { remember(e && (e.message || (e.target && e.target.src))); }, true);
  window.addEventListener('unhandledrejection', function (e) { remember(e && e.reason && (e.reason.message || e.reason)); });

  setTimeout(function () {
    if (window.__klDone) return;                  // 앱이 정상 시작을 끝냄 → 할 일 없음
    var splash = document.getElementById('splash');
    if (splash && splash.parentNode) splash.parentNode.removeChild(splash);
    var view = document.getElementById('view');
    if (!view) return;
    var ua = navigator.userAgent || '';
    var box = document.createElement('div');
    box.style.cssText = 'padding:32px 20px;text-align:center;font-family:sans-serif;line-height:1.6';
    function line(text, bold) { var p = document.createElement('p'); p.textContent = text; if (bold) p.style.fontWeight = '700'; box.appendChild(p); }
    line('KoreaLink could not start in this browser.', true);
    line('Please open this page in Chrome or Safari.');
    line('이 브라우저에서는 앱이 열리지 않습니다. 크롬 또는 사파리로 열어 주세요.');
    var url = location.href.split('#')[0];
    var a = document.createElement('a');
    a.textContent = 'Open in browser / 브라우저로 열기';
    a.style.cssText = 'display:inline-block;margin:12px 0;padding:12px 20px;border-radius:12px;background:#7459d9;color:#fff;text-decoration:none;font-weight:700';
    a.href = /KAKAOTALK/i.test(ua) ? 'kakaotalk://web/openExternal?url=' + encodeURIComponent(url) : url;
    box.appendChild(a);
    if (lastError) { var s = document.createElement('p'); s.textContent = lastError; s.style.cssText = 'font-size:11px;color:#888;word-break:break-all'; box.appendChild(s); }
    while (view.firstChild) view.removeChild(view.firstChild);
    view.appendChild(box);
  }, 9000);
})();
