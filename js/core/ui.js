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

// 사진 크게 보기: 화면을 꽉 채워 사진 전체를 보여주고, 두 손가락으로 확대/축소, 확대 후 한 손가락으로 이동.
// 한 번 누르면: 확대 상태면 원래 크기로, 원래 크기면 닫힘. (PC: 마우스 휠 확대, +/- 버튼, Esc 닫기)
export function openPhotoViewer(src, alt = '') {
  const MAX = 6;
  const img = h('img', { src, alt, decoding: 'async', draggable: 'false' });
  const stage = h('div', { class: 'pv-stage' }, img);
  let dlg;
  let sc = 1, tx = 0, ty = 0;
  const pts = new Map();
  let pinch = null, moved = 0, downAt = 0;

  const clamp = () => {
    const mx = Math.max(0, (img.clientWidth * sc - stage.clientWidth) / 2);
    const my = Math.max(0, (img.clientHeight * sc - stage.clientHeight) / 2);
    tx = Math.min(mx, Math.max(-mx, tx));
    ty = Math.min(my, Math.max(-my, ty));
  };
  const apply = () => {
    if (sc <= 1) { sc = 1; tx = 0; ty = 0; }
    clamp();
    img.style.setProperty('transform', `translate(${tx}px, ${ty}px) scale(${sc})`);
    stage.classList.toggle('zoomed', sc > 1);
  };
  const zoomAt = (ns, cx, cy) => {                       // (cx, cy) = 화면 중앙 기준 좌표, 그 점을 고정한 채 확대
    ns = Math.min(MAX, Math.max(1, ns));
    const k = ns / sc;
    tx = cx - (cx - tx) * k;
    ty = cy - (cy - ty) * k;
    sc = ns;
    apply();
  };
  const center = (e) => { const r = stage.getBoundingClientRect(); return { x: e.clientX - r.left - r.width / 2, y: e.clientY - r.top - r.height / 2 }; };
  const dist = () => { const [a, b2] = [...pts.values()]; return Math.hypot(a.x - b2.x, a.y - b2.y) || 1; };
  const mid = () => { const [a, b2] = [...pts.values()]; const r = stage.getBoundingClientRect(); return { x: (a.x + b2.x) / 2 - r.left - r.width / 2, y: (a.y + b2.y) / 2 - r.top - r.height / 2 }; };

  stage.addEventListener('pointerdown', (e) => {
    try { stage.setPointerCapture(e.pointerId); } catch { /* 일부 브라우저는 무시 */ }
    pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pts.size === 1) { moved = 0; downAt = Date.now(); }
    if (pts.size === 2) { const m = mid(); pinch = { d: dist(), sc, tx, ty, mx: m.x, my: m.y }; moved = 99; }
  });
  stage.addEventListener('pointermove', (e) => {
    const prev = pts.get(e.pointerId);
    if (!prev) return;
    pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pts.size >= 2 && pinch) {
      const ns = Math.min(MAX, Math.max(1, pinch.sc * dist() / pinch.d));
      const m = mid(), k = ns / pinch.sc;
      sc = ns;
      tx = m.x - (pinch.mx - pinch.tx) * k;
      ty = m.y - (pinch.my - pinch.ty) * k;
      apply();
    } else if (pts.size === 1) {
      moved += Math.abs(e.clientX - prev.x) + Math.abs(e.clientY - prev.y);
      if (sc > 1) { tx += e.clientX - prev.x; ty += e.clientY - prev.y; apply(); }
    }
  });
  const up = (e) => {
    if (!pts.has(e.pointerId)) return;
    const wasSingle = pts.size === 1;
    pts.delete(e.pointerId);
    if (pts.size < 2) pinch = null;
    if (wasSingle && e.type === 'pointerup' && moved < 10 && Date.now() - downAt < 500) {
      if (sc > 1) { sc = 1; apply(); } else dlg.close('cancel');        // 한 번 더 누르면 닫힘
    }
    if (pts.size === 1) { const [id, p0] = [...pts.entries()][0]; pts.set(id, p0); moved = 99; }
  };
  stage.addEventListener('pointerup', up);
  stage.addEventListener('pointercancel', up);
  stage.addEventListener('wheel', (e) => { e.preventDefault(); const c = center(e); zoomAt(sc * (e.deltaY < 0 ? 1.2 : 1 / 1.2), c.x, c.y); }, { passive: false });
  stage.addEventListener('dblclick', (e) => { e.preventDefault(); });

  const btn = (label, fn, cls = '') => h('button', { class: `btn btn-soft pv-btn ${cls}`, type: 'button', 'aria-label': label, onClick: (e) => { e.stopPropagation(); fn(); } }, label);
  const bar = h('div', { class: 'pv-bar' },
    btn('\u2212', () => zoomAt(sc / 1.5, 0, 0)), btn('+', () => zoomAt(sc * 1.5, 0, 0)),
    h('button', { class: 'btn btn-soft pv-btn', type: 'button', onClick: (e) => { e.stopPropagation(); dlg.close('cancel'); } }, t('common.close')));
  bar.addEventListener('pointerdown', (e) => e.stopPropagation());
  bar.addEventListener('pointerup', (e) => e.stopPropagation());
  dlg = openDialog(h('div', { class: 'pv' }, stage, bar));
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
