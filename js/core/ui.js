// ui.js | 여러 화면에서 함께 쓰는 작은 화면 조각들 (알림, 확인창, 아바타 등)
import { h, icon } from './dom.js';
import { t } from './i18n.js';
import { publicUrl } from './supabase.js';
import { countryName } from './countries.js';

// ---- 잠깐 떴다 사라지는 알림 ------------------------------------------------
export function toast(message, type = 'info') {
  let host = document.getElementById('toasts');
  if (!host) {
    host = h('div', { id: 'toasts', role: 'status', 'aria-live': 'polite' });
    document.body.append(host);
  }
  const el = h('div', { class: `toast toast-${type}` }, message);
  host.append(el);
  setTimeout(() => {
    el.classList.add('out');
    setTimeout(() => el.remove(), 300);
  }, 3500);
}

// ---- 팝업(대화상자) ----------------------------------------------------------
export function openDialog(content, { onClose } = {}) {
  const dlg = h('dialog', { class: 'dialog' }, content);
  document.body.append(dlg);
  dlg.addEventListener('close', () => {
    dlg.remove();
    onClose?.(dlg.returnValue);
  });
  dlg.addEventListener('click', (e) => { if (e.target === dlg) dlg.close('cancel'); }); // 바깥을 누르면 닫힘
  dlg.showModal();
  return dlg;
}

// 사진 크게 보기: 화면을 꽉 채워 사진 전체를 보여줌.
//  - 사진이 여러 장이면 좌우로 밀어서 넘김(처음/끝에서는 고무줄처럼 늘어났다 튕겨 돌아옴)
//  - 두 손가락 확대/축소, 확대 후 한 손가락 이동
//  - 한 번 누르면: 확대 상태 → 원래 크기, 원래 크기 → 닫힘 (PC: 휠 확대, 방향키 넘김, Esc 닫기)
export function openPhotoViewer(srcs, startIndex = 0, alt = '') {
  const list = Array.isArray(srcs) ? srcs : [srcs];
  const n = list.length;
  const MAX = 6;
  let idx = Math.min(Math.max(startIndex, 0), n - 1);
  let sc = 1, tx = 0, ty = 0, dragX = 0;
  let dlg;
  const imgs = list.map(() => h('img', { alt, decoding: 'async', draggable: 'false' }));
  const strip = h('div', { class: 'pv-strip' }, imgs.map((im) => h('div', { class: 'pv-slide' }, im)));
  const stage = h('div', { class: 'pv-stage' }, strip);
  const counter = h('span', { class: 'pv-count', hidden: n < 2 });

  const W = () => stage.clientWidth || window.innerWidth;
  const ensure = (i) => { for (const j of [i - 1, i, i + 1]) if (imgs[j] && !imgs[j].getAttribute('src')) imgs[j].setAttribute('src', list[j]); };
  const place = (animate) => {
    strip.style.setProperty('transition', animate ? 'transform .28s cubic-bezier(.2, 1.25, .4, 1)' : 'none');
    strip.style.setProperty('transform', `translate3d(${-idx * W() + dragX}px, 0, 0)`);
    counter.textContent = `${idx + 1} / ${n}`;
  };
  const cur = () => imgs[idx];
  const clamp = () => {
    const im = cur();
    const mx = Math.max(0, (im.clientWidth * sc - stage.clientWidth) / 2);
    const my = Math.max(0, (im.clientHeight * sc - stage.clientHeight) / 2);
    tx = Math.min(mx, Math.max(-mx, tx));
    ty = Math.min(my, Math.max(-my, ty));
  };
  const apply = () => {
    if (sc <= 1) { sc = 1; tx = 0; ty = 0; }
    clamp();
    cur().style.setProperty('transform', `translate(${tx}px, ${ty}px) scale(${sc})`);
    stage.classList.toggle('zoomed', sc > 1);
  };
  const resetZoom = () => { sc = 1; tx = 0; ty = 0; apply(); };
  const zoomAt = (ns, cx, cy) => {
    ns = Math.min(MAX, Math.max(1, ns));
    const k = ns / sc;
    tx = cx - (cx - tx) * k; ty = cy - (cy - ty) * k; sc = ns;
    apply();
  };
  const go = (to) => {                                    // 다른 사진으로 (범위를 벗어나면 제자리로 튕김)
    if (to >= 0 && to < n && to !== idx) { resetZoom(); idx = to; ensure(idx); }
    dragX = 0; place(true);
  };

  const pts = new Map();
  let pinch = null, mode = null, sx = 0, sy = 0, lastX = 0, lastY = 0, moved = 0, downAt = 0, lastT = 0, vx = 0;
  const rel = (x, y) => { const r = stage.getBoundingClientRect(); return { x: x - r.left - r.width / 2, y: y - r.top - r.height / 2 }; };
  const two = () => { const [a, c] = [...pts.values()]; return { d: Math.hypot(a.x - c.x, a.y - c.y) || 1, ...rel((a.x + c.x) / 2, (a.y + c.y) / 2) }; };

  stage.addEventListener('pointerdown', (e) => {
    try { stage.setPointerCapture(e.pointerId); } catch { /* 무시 */ }
    pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pts.size === 1) { mode = null; moved = 0; sx = lastX = e.clientX; sy = lastY = e.clientY; downAt = lastT = Date.now(); vx = 0; }
    if (pts.size === 2) {
      if (mode === 'swipe') { dragX = 0; place(true); }
      const m = two(); pinch = { d: m.d, sc, tx, ty, mx: m.x, my: m.y }; mode = 'pinch'; moved = 99;
    }
  });
  stage.addEventListener('pointermove', (e) => {
    if (!pts.has(e.pointerId)) return;
    pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (mode === 'pinch' && pts.size >= 2 && pinch) {
      const m = two(), ns = Math.min(MAX, Math.max(1, pinch.sc * m.d / pinch.d)), k = ns / pinch.sc;
      sc = ns; tx = m.x - (pinch.mx - pinch.tx) * k; ty = m.y - (pinch.my - pinch.ty) * k; apply();
      return;
    }
    if (pts.size !== 1) return;
    const dx = e.clientX - sx, dy = e.clientY - sy;
    moved = Math.max(moved, Math.abs(dx) + Math.abs(dy));
    const now = Date.now();
    if (now > lastT) vx = (e.clientX - lastX) / (now - lastT);
    if (mode === null && moved > 12) mode = sc > 1 ? 'pan' : (Math.abs(dx) > Math.abs(dy) ? 'swipe' : 'none');
    if (mode === 'pan') { tx += e.clientX - lastX; ty += e.clientY - lastY; apply(); }
    else if (mode === 'swipe') {
      const atEdge = (idx === 0 && dx > 0) || (idx === n - 1 && dx < 0);
      dragX = atEdge ? dx * 0.3 : dx;                    // 끝에서는 저항이 생겨 잘 안 밀림
      place(false);
    }
    lastX = e.clientX; lastY = e.clientY; lastT = now;
  });
  const up = (e) => {
    if (!pts.has(e.pointerId)) return;
    const single = pts.size === 1;
    pts.delete(e.pointerId);
    if (pts.size < 2) pinch = null;
    if (!single) { if (pts.size === 1) { mode = 'none'; moved = 99; } return; }
    if (mode === 'swipe') {
      const dx = e.clientX - sx;
      const far = Math.abs(dx) > W() * 0.18 || Math.abs(vx) > 0.45;
      go(far ? idx + (dx < 0 ? 1 : -1) : idx);
    } else if (mode === null && e.type === 'pointerup' && moved < 16 && Date.now() - downAt < 700) {
      if (sc > 1) resetZoom(); else dlg.close('cancel');          // 한 번 누르면 원래 크기, 한 번 더 누르면 닫힘
    }
    mode = null;
  };
  stage.addEventListener('pointerup', up);
  stage.addEventListener('pointercancel', up);
  stage.addEventListener('wheel', (e) => { e.preventDefault(); const c = rel(e.clientX, e.clientY); zoomAt(sc * (e.deltaY < 0 ? 1.2 : 1 / 1.2), c.x, c.y); }, { passive: false });
  const onKey = (e) => { if (e.key === 'ArrowRight') go(idx + 1); else if (e.key === 'ArrowLeft') go(idx - 1); };
  const onResize = () => { place(false); apply(); };
  window.addEventListener('keydown', onKey);
  window.addEventListener('resize', onResize);

  const btn = (label, fn) => h('button', { class: 'btn btn-soft pv-btn', type: 'button', 'aria-label': label, onClick: (e) => { e.stopPropagation(); fn(); } }, label);
  const bar = h('div', { class: 'pv-bar' }, counter,
    btn('\u2212', () => zoomAt(sc / 1.5, 0, 0)), btn('+', () => zoomAt(sc * 1.5, 0, 0)),
    h('button', { class: 'btn btn-soft pv-btn', type: 'button', onClick: (e) => { e.stopPropagation(); dlg.close('cancel'); } }, t('common.close')));
  dlg = openDialog(h('div', { class: 'pv' }, stage, bar), {
    onClose: () => { window.removeEventListener('keydown', onKey); window.removeEventListener('resize', onResize); },
  });
  ensure(idx); place(false);
  return dlg;
}

// "정말 삭제할까요?" 같은 확인창. 확인하면 true, 취소하면 false
export function confirmDialog(message, { title, confirmText, cancelText, danger = false } = {}) {
  return new Promise((resolve) => {
    const form = h('form', { method: 'dialog', class: 'dialog-body' },
      title && h('h3', null, title),
      h('p', null, message),
      h('div', { class: 'dialog-actions' },
        h('button', { class: 'btn btn-ghost', value: 'cancel', formnovalidate: true }, cancelText ?? t('common.cancel')),
        h('button', { class: `btn ${danger ? 'btn-danger' : 'btn-primary'}`, value: 'ok', autofocus: true }, confirmText ?? t('common.confirm'))));
    openDialog(form, { onClose: (rv) => resolve(rv === 'ok') });
  });
}

// ---- 상태 표시 ---------------------------------------------------------------
export const spinner = () => h('div', { class: 'spinner-wrap', role: 'status', 'aria-label': t('common.loading') }, h('div', { class: 'spinner' }));

export function emptyState({ iconName = 'compass', title, text, action } = {}) {
  return h('div', { class: 'empty' },
    h('div', { class: 'empty-icon' }, icon(iconName, 32)),
    title && h('h3', null, title),
    text && h('p', null, text),
    action);
}

export function errorBox(message, onRetry) {
  return h('div', { class: 'empty empty-error', role: 'alert' },
    h('p', null, message),
    onRetry && h('button', { class: 'btn btn-soft', onClick: onRetry }, t('common.retry')));
}

// ---- 프로필 사진 (작은 동그라미). 사진이 없으면 이름 첫 글자를 보여 줍니다 ----------------
//   눌러도 확대되지 않습니다: 그냥 그림일 뿐 클릭 동작이 없고, 길게 눌러 미리보기/끌어서 저장도 막아 둡니다(CSS .avatar).
const AVATAR_TINTS = 6;
function avatarInitial(profile) {
  const name = String(profile?.display_name || profile?.username || '?').trim();
  return [...name][0]?.toUpperCase() ?? '?';
}
function avatarTint(profile) {
  const seed = String(profile?.id || profile?.username || profile?.display_name || '?');
  let n = 0;
  for (let i = 0; i < seed.length; i += 1) n = (n * 31 + seed.charCodeAt(i)) >>> 0;
  return n % AVATAR_TINTS;
}
export function avatar(profile, size = 40) {
  const wrap = h('span', { class: `avatar avatar-tint-${avatarTint(profile)}`, 'aria-hidden': 'true' });
  wrap.style.setProperty('--size', `${size}px`);
  const initial = () => wrap.replaceChildren(h('span', { class: 'avatar-initial' }, avatarInitial(profile)));
  const src = profile?.avatar_path ? publicUrl('avatars', profile.avatar_path) : '';
  if (!src) { initial(); return wrap; }
  const img = h('img', { src, alt: '', width: size, height: size, loading: 'lazy', decoding: 'async' });
  img.draggable = false;                                   // 끌어서 저장/확대 미리보기 방지
  img.addEventListener('error', initial);
  wrap.append(img);
  return wrap;
}

export function displayName(profile) {
  return profile?.display_name || profile?.username || '—';
}

// 국기: 국가를 설정한 회원만 표시. 그림 파일(icons/flags)이라 Windows/안드로이드/아이폰 어디서나 똑같이 보입니다.
export function flagImg(code, height = 15) {
  if (!/^[A-Z]{2}$/.test(code ?? '')) return null;
  const img = h('img', { class: 'flag-img', src: `icons/flags/${code.toLowerCase()}.svg`, alt: '', width: Math.round(height * 4 / 3), height, loading: 'lazy', decoding: 'async' });
  img.addEventListener('error', () => img.remove());
  return img;
}
export function flagBadge(code) {
  const img = flagImg(code);
  if (!img) return null;
  return h('span', { class: 'flag', role: 'img', 'aria-label': countryName(code), title: countryName(code) }, img);
}

// 이름 + 국기 (글 카드/댓글/채팅/글 상세에서 공통 사용)
export function nameWithFlag(profile) {
  return h('span', { class: 'name-flag' }, displayName(profile), flagBadge(profile?.country));
}
