// blocks.ui.js | 차단 버튼(확인창 포함)과 "차단한 회원" 목록 카드
import { h, icon, clear } from '../../core/dom.js';
import { t } from '../../core/i18n.js';
import { avatar, displayName, toast, confirmDialog, spinner } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { navigate } from '../../core/router.js';
import * as svc from './blocks.service.js';

// 차단 버튼: 누르면 확인창 -> 차단 -> onDone (기본: 둘러보기 화면으로 이동)
export function blockButton(author, { onDone, cls = 'btn btn-text btn-sm' } = {}) {
  return h('button', { class: cls, type: 'button', onClick: async () => {
    if (!(await confirmDialog(t('block.confirmText'), { danger: true, title: t('block.confirmTitle', { name: displayName(author) }), confirmText: t('block.btn') }))) return;
    try {
      await svc.blockUser(author.id);
      toast(t('block.done'));
      (onDone ?? (() => navigate('#/explore')))();
    } catch (ex) { toast(friendlyError(ex), 'error'); }
  } }, icon('user', 16), t('block.btn'));
}

// 해제 버튼 (공개 프로필 화면용)
export function unblockButton(author, { onDone } = {}) {
  return h('button', { class: 'btn btn-outline btn-sm', type: 'button', onClick: async () => {
    try {
      await svc.unblockUser(author.id);
      toast(t('block.undone'));
      (onDone ?? (() => location.reload()))();
    } catch (ex) { toast(friendlyError(ex), 'error'); }
  } }, icon('user', 16), t('block.unblock'));
}

// 내 프로필 화면의 "차단한 회원" 카드
export function blockedListCard() {
  const list = h('div', { class: 'stack' }, spinner());
  async function load() {
    try {
      const rows = await svc.listBlocked();
      clear(list);
      if (rows.length === 0) { list.append(h('p', { class: 'muted small' }, t('block.listEmpty'))); return; }
      for (const u of rows) {
        const row = h('div', { class: 'info-row' },
          avatar(u, 34),
          h('span', { class: 'info-value' }, displayName(u), ' ', h('span', { class: 'muted small' }, `@${u.username}`)),
          h('button', { class: 'btn btn-outline btn-sm', type: 'button', onClick: async () => {
            try { await svc.unblockUser(u.id); row.remove(); toast(t('block.undone')); if (!list.children.length) load(); }
            catch (ex) { toast(friendlyError(ex), 'error'); }
          } }, t('block.unblock')));
        list.append(row);
      }
    } catch (ex) { clear(list); list.append(h('p', { class: 'muted small' }, friendlyError(ex))); }
  }
  load();
  return h('div', { class: 'card stack' }, h('h2', null, t('block.listTitle')), h('p', { class: 'muted small' }, t('block.listHint')), list);
}
