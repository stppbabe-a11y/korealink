// admin.view.js | 관리자 화면 (신고 처리 / 회원 관리 / 채팅방 관리)
// 이 파일은 관리자만 내려받습니다 (routes.js 에서 필요할 때만 불러옴).
// 일반 회원이 주소를 직접 입력해도 router 가 막고, 설령 뚫어도 서버 함수가 'forbidden' 을 돌려줍니다.
import { h, icon, clear } from '../../core/dom.js';
import { t, timeAgo, formatStamp } from '../../core/i18n.js';
import { field, formError, runBusy } from '../../core/form.js';
import { toast, spinner, emptyState, errorBox, confirmDialog } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { debounce } from '../../core/utils.js';
import * as admin from './admin.service.js';
import { roomName } from '../chat/chat.service.js';

export function adminView({ root }) {
  const tabs = ['users', 'comments', 'reports', 'rooms'];
  let current = 'users';
  const body = h('div', { class: 'admin-body' });
  const tabBar = h('div', { class: 'chips', role: 'tablist' });

  function paintTabs() {
    clear(tabBar);
    for (const k of tabs) {
      tabBar.append(h('button', {
        class: `chip${current === k ? ' active' : ''}`, type: 'button', role: 'tab', 'aria-selected': String(current === k),
        onClick: () => { current = k; paintTabs(); show(); },
      }, t(`admin.tab.${k}`)));
    }
  }
  function show() {
    clear(body);
    ({ reports: reportsTab, users: usersTab, comments: commentsTab, rooms: roomsTab })[current](body);
  }

  root.append(
    h('section', { class: 'hero hero-admin' }, h('h1', null, icon('shield', 26), ' ', t('nav.admin')), h('p', null, t('admin.subtitle'))),
    tabBar, body);
  paintTabs();
  show();
}

// ------------------------------------------------------------------ 신고
function reportsTab(host) {
  let status = 'open';
  const list = h('div', { class: 'stack' });
  const statusSel = h('select', { class: 'select-sm', 'aria-label': t('admin.status') },
    ['open', 'resolved', 'dismissed'].map((s) => h('option', { value: s }, t(`admin.status.${s}`))));
  statusSel.addEventListener('change', () => { status = statusSel.value; load(); });
  host.append(statusSel, list);

  async function load() {
    list.replaceChildren(spinner());
    try {
      const rows = await admin.listReports(status);
      clear(list);
      if (rows.length === 0) return list.append(emptyState({ iconName: 'check', title: t('admin.noReports') }));
      rows.forEach((r) => list.append(reportCard(r)));
    } catch (ex) { list.replaceChildren(errorBox(friendlyError(ex), load)); }
  }

  function reportCard(r) {
    const card = h('div', { class: 'card report-card' });
    const act = (fn, doneKey) => async () => {
      try { await fn(); toast(t(doneKey), 'success'); card.remove(); }
      catch (ex) { toast(friendlyError(ex), 'error'); }
    };
    card.append(
      h('div', { class: 'chips-row' },
        h('span', { class: 'badge' }, t(`admin.type.${r.target_type}`)),
        h('span', { class: 'badge badge-warn' }, t(`report.${r.reason}`)),
        h('span', { class: 'muted small' }, `${timeAgo(r.created_at)} · ${t('admin.reportedBy', { name: r.reporter_username ?? '—' })}`)),
      h('blockquote', { class: 'snapshot' }, r.snapshot ?? '—'),
      h('p', { class: 'muted small' }, t('admin.author', { name: r.target_author_username ?? '—' })),
      r.note && h('p', { class: 'small' }, `“${r.note}”`),
      h('div', { class: 'actions wrap' },
        r.target_type !== 'message' && h('button', { class: 'btn btn-soft btn-sm', type: 'button',
          onClick: act(async () => { await admin.setHidden(r.target_type, r.target_id, true); await admin.resolveReport(r.id, 'resolved'); }, 'admin.hidden') }, t('admin.hide')),
        r.target_type === 'message' && h('button', { class: 'btn btn-soft btn-sm danger', type: 'button',
          onClick: act(async () => { await admin.deleteMessage(Number(r.target_id)); await admin.resolveReport(r.id, 'resolved'); }, 'common.deleted') }, t('common.delete')),
        r.target_author_id && h('button', { class: 'btn btn-soft btn-sm danger', type: 'button',
          onClick: async () => {
            if (!(await confirmDialog(t('admin.banConfirm', { name: r.target_author_username ?? '' }), { danger: true }))) return;
            act(async () => { await admin.setBan(r.target_author_id, true); await admin.resolveReport(r.id, 'resolved'); }, 'admin.banned')();
          } }, t('admin.ban')),
        status === 'open' && h('button', { class: 'btn btn-text btn-sm', type: 'button',
          onClick: act(() => admin.resolveReport(r.id, 'dismissed'), 'admin.dismissed') }, t('admin.dismiss')),
        r.target_type === 'post' && h('a', { class: 'btn btn-text btn-sm', href: `#/posts/${r.target_id}` }, t('admin.view'))));
    return card;
  }
  load();
}

// ------------------------------------------------------------------ 회원
const USER_PAGE = 30;

// 목록 맨 아래의 "더 보기" 칸이 화면에 보이면 자동으로 다음 묶음을 불러옵니다. (버튼은 자동 불러오기가 안 되는 브라우저용으로 남김)
function autoMore(btn, loadMore) {
  if (typeof IntersectionObserver !== 'function') return () => {};
  const io = new IntersectionObserver((entries) => {
    if (entries.some((e) => e.isIntersecting) && !btn.hidden && !btn.disabled) loadMore();
  }, { rootMargin: '300px 0px' });
  io.observe(btn);
  // 다음 묶음을 받은 뒤에도 칸이 화면에 남아 있으면(목록이 짧을 때) 다시 확인하도록 관찰을 새로 시작
  return () => { io.unobserve(btn); io.observe(btn); };
}

function usersTab(host) {
  const list = h('div', { class: 'stack' });
  const stats = h('div', { class: 'admin-stats' });
  const sources = h('p', { class: 'muted small' });
  const more = h('button', { class: 'btn btn-soft', type: 'button', hidden: true }, t('admin.more'));
  const q = h('input', { type: 'search', class: 'search-input', placeholder: t('admin.searchUsers'), maxlength: 40, 'aria-label': t('admin.searchUsers') });
  const sortSel = h('select', { class: 'select-sm', 'aria-label': t('admin.sort') },
    ['recent', 'new', 'old', 'last_post', 'posts', 'likes', 'points'].map((k) => h('option', { value: k }, t(`admin.sort.${k}`))));
  host.append(stats, sources, h('div', { class: 'admin-tools' }, h('div', { class: 'search-wrap' }, icon('search', 18), q), sortSel), list, h('div', { class: 'admin-more' }, more));
  let offset = 0;

  async function loadStats() {
    try {
      const s = await admin.userStats();
      const cell = (key, n) => h('div', { class: 'admin-stat' }, h('strong', null, String(n ?? 0)), h('span', null, t(`admin.stats.${key}`)));
      stats.replaceChildren(cell('total', s.total), cell('active24', s.active_24h), cell('active7', s.active_7d), cell('new7', s.new_7d), cell('banned', s.banned));
    } catch (ex) { stats.replaceChildren(errorBox(friendlyError(ex), loadStats)); }
  }

  async function loadSources() {
    try {
      const rows = await admin.signupSources();
      const list_ = rows.map((r) => `${t(r.source === 'skip' ? 'admin.source.skip' : `signup.${r.source}`)} ${r.n}`).join(' · ');
      sources.textContent = `${t('admin.source.title')}: ${list_ || '—'}`;
    } catch (ex) { console.warn('[admin] signup sources failed', ex); }   // SQL 038 전이면 표시 안 함
  }

  async function load(append = false) {
    if (!append) { offset = 0; list.replaceChildren(spinner()); more.hidden = true; }
    else more.disabled = true;
    try {
      const rows = await admin.listUsers(q.value.trim(), { offset, sort: sortSel.value, limit: USER_PAGE });
      if (!append) clear(list);
      if (!append && rows.length === 0) return list.append(emptyState({ title: t('post.noResults') }));
      rows.forEach((u) => list.append(userRow(u)));
      offset += rows.length;
      more.hidden = rows.length < USER_PAGE;
    } catch (ex) { if (append) toast(friendlyError(ex), 'error'); else list.replaceChildren(errorBox(friendlyError(ex), () => load())); }
    finally { more.disabled = false; recheck(); }
  }

  function userRow(u) {
    const btn = h('button', { class: `btn btn-sm ${u.is_banned ? 'btn-soft' : 'btn-soft danger'}`, type: 'button' },
      u.is_banned ? t('admin.unban') : t('admin.ban'));
    const badge = h('span', { class: 'badge badge-warn', hidden: !u.is_banned }, t('admin.banned'));
    btn.addEventListener('click', async () => {
      const next = !u.is_banned;
      if (next && !(await confirmDialog(t('admin.banConfirm', { name: u.username }), { danger: true }))) return;
      try {
        await admin.setBan(u.id, next);
        u.is_banned = next;
        btn.textContent = next ? t('admin.unban') : t('admin.ban');
        btn.classList.toggle('danger', !next);
        badge.hidden = !next;
        toast(t(next ? 'admin.banned' : 'admin.unbanned'), 'success');
        loadStats();
      } catch (ex) { toast(friendlyError(ex), 'error'); }
    });
    const seen = u.last_seen_at
      ? `${t('admin.lastSeen')}: ${formatStamp(u.last_seen_at)} (${timeAgo(u.last_seen_at)})`
      : `${t('admin.lastSeen')}: ${t('admin.neverSeen')}`;
    const active = !!u.last_seen_at && Date.now() - new Date(u.last_seen_at).getTime() < 24 * 60 * 60 * 1000;   // 24시간 안에 방문하면 "활동중"(초록)
    return h('div', { class: 'card user-row user-row-admin' },
      h('div', { class: 'user-main' },
        h('a', { href: `#/u/${encodeURIComponent(u.username)}` }, h('strong', null, u.display_name || u.username), h('span', { class: 'muted' }, ` @${u.username}`)),
        h('span', { class: `status-pill ${active ? 'on' : 'off'}` }, h('i', { class: 'status-dot' }), t(active ? 'admin.statusOn' : 'admin.statusOff')),
        u.role === 'admin' && h('span', { class: 'badge' }, t('admin.roleAdmin')),
        badge, h('span', { class: 'spacer' }),
        u.role !== 'admin' && btn),
      h('p', { class: 'muted small user-line' }, icon('mail', 13), ` ${u.email || '—'}`),
      h('p', { class: 'muted small user-line' }, seen),
      h('p', { class: 'muted small user-line' },
        `${t('admin.lastPost')}: ${u.last_post_at ? `${formatStamp(u.last_post_at)} (${timeAgo(u.last_post_at)})` : '—'} · ${t('admin.points')}: ${u.points ?? 0}`),
      h('p', { class: 'muted small user-line' },
        `${t('admin.activity', { p: u.post_count, c: u.comment_count, m: u.chat_count, u: u.meetup_count, l: u.like_count ?? 0 })} · ${t('admin.joined')}: ${formatStamp(u.created_at)}`));
  }

  q.addEventListener('input', debounce(() => load(), 350));
  sortSel.addEventListener('change', () => load());
  more.addEventListener('click', () => load(true));
  const recheck = autoMore(more, () => load(true));
  loadStats();
  loadSources();
  load();
}

// ------------------------------------------------------------------ 댓글 (모든 글의 모든 댓글)
function commentsTab(host) {
  const list = h('div', { class: 'stack' });
  const total = h('p', { class: 'muted small' });
  const more = h('button', { class: 'btn btn-soft', type: 'button', hidden: true }, t('admin.more'));
  const q = h('input', { type: 'search', class: 'search-input', placeholder: t('admin.cmt.search'), maxlength: 40, 'aria-label': t('admin.cmt.search') });
  host.append(h('div', { class: 'admin-tools' }, h('div', { class: 'search-wrap' }, icon('search', 18), q)), total, list, h('div', { class: 'admin-more' }, more));
  let offset = 0;

  async function load(append = false) {
    if (!append) { offset = 0; list.replaceChildren(spinner()); more.hidden = true; }
    else more.disabled = true;
    try {
      const rows = await admin.listComments(q.value.trim(), { offset, limit: USER_PAGE });
      if (!append) clear(list);
      if (!append && rows.length === 0) { total.textContent = ''; return list.append(emptyState({ title: t('post.noResults') })); }
      if (rows.length) total.textContent = t('admin.cmt.total', { n: Number(rows[0].total) });
      rows.forEach((c) => list.append(commentRow(c)));
      offset += rows.length;
      more.hidden = rows.length < USER_PAGE;
    } catch (ex) { if (append) toast(friendlyError(ex), 'error'); else list.replaceChildren(errorBox(friendlyError(ex), () => load())); }
    finally { more.disabled = false; }
  }

  function commentRow(c) {
    const badge = h('span', { class: 'badge badge-warn', hidden: !c.is_hidden }, t('admin.cmt.hidden'));
    const hideBtn = h('button', { class: 'btn btn-sm btn-soft', type: 'button' }, t(c.is_hidden ? 'admin.cmt.show' : 'admin.cmt.hide'));
    const delBtn = h('button', { class: 'btn btn-sm btn-soft danger', type: 'button' }, t('common.delete'));
    const row = h('div', { class: 'card user-row user-row-admin' },
      h('div', { class: 'user-main' },
        h('a', { href: `#/u/${encodeURIComponent(c.username || '')}` }, h('strong', null, c.display_name || c.username || '?'), h('span', { class: 'muted' }, ` @${c.username || '?'}`)),
        c.parent_id && h('span', { class: 'badge' }, t('admin.cmt.reply')),
        badge, h('span', { class: 'spacer' }), hideBtn, delBtn),
      h('p', { class: 'cmt-body' }, c.body),
      h('p', { class: 'muted small user-line' },
        h('a', { href: `#/posts/${c.post_id}` }, `${t('admin.cmt.onPost')}: ${c.post_title || '—'}`),
        ` · ${formatStamp(c.created_at)} (${timeAgo(c.created_at)}) · ♥ ${c.like_count ?? 0}`));
    hideBtn.addEventListener('click', async () => {
      const next = !c.is_hidden;
      try {
        await admin.setHidden('comment', c.id, next);
        c.is_hidden = next;
        hideBtn.textContent = t(next ? 'admin.cmt.show' : 'admin.cmt.hide');
        badge.hidden = !next;
        toast(t('common.saved'), 'success');
      } catch (ex) { toast(friendlyError(ex), 'error'); }
    });
    delBtn.addEventListener('click', async () => {
      if (!(await confirmDialog(t('admin.cmt.delConfirm'), { danger: true }))) return;
      try {
        await admin.deleteComment(c.id);
        row.remove();
        toast(t('common.deleted'), 'success');
      } catch (ex) { toast(friendlyError(ex), 'error'); }
    });
    return row;
  }

  q.addEventListener('input', debounce(() => load(), 350));
  more.addEventListener('click', () => load(true));
  load();
}

// ------------------------------------------------------------------ 채팅방
function roomsTab(host) {
  const list = h('div', { class: 'stack' });
  const slug = field({ label: t('admin.roomSlug'), name: 'slug', required: true, minlength: 2, maxlength: 30, pattern: '[a-z0-9\\-]{2,30}', hint: t('admin.roomSlugHint') });
  const name = field({ label: t('admin.roomName'), name: 'name', required: true, maxlength: 60 });
  const desc = field({ label: t('admin.roomDesc'), name: 'desc', maxlength: 200 });
  const err = formError();
  const form = h('form', { class: 'card stack' }, h('h3', null, t('admin.newRoom')), slug.root, name.root, desc.root, err.el,
    h('button', { class: 'btn btn-primary', type: 'submit' }, t('common.create')));
  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    err.set('');
    try {
      await runBusy(form, () => admin.createRoom({ slug: slug.input.value.trim(), name: name.input.value.trim(), description: desc.input.value.trim() }));
      form.reset();
      toast(t('common.saved'), 'success');
      load();
    } catch (ex) { err.set(friendlyError(ex)); }
  });
  host.append(form, list);

  async function load() {
    list.replaceChildren(spinner());
    try {
      const rooms = await admin.listAllRooms();
      clear(list);
      rooms.forEach((r) => {
        const toggle = h('button', { class: 'btn btn-soft btn-sm', type: 'button' }, r.is_active ? t('admin.closeRoom') : t('admin.openRoom'));
        toggle.addEventListener('click', async () => {
          try { await admin.setRoomActive(r.id, !r.is_active); toast(t('common.saved'), 'success'); load(); }
          catch (ex) { toast(friendlyError(ex), 'error'); }
        });
        list.append(h('div', { class: 'card user-row' },
          h('strong', null, roomName(r)), h('span', { class: 'muted' }, `#${r.slug}`),
          !r.is_active && h('span', { class: 'badge badge-warn' }, t('chat.closed')),
          h('span', { class: 'spacer' }), toggle));
      });
    } catch (ex) { list.replaceChildren(errorBox(friendlyError(ex), load)); }
  }
  load();
}
