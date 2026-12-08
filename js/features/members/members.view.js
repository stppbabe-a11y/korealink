// members.view.js | "글로벌 프렌즈" 회원 목록 화면 (#/members): 프로필 사진 + 이름 + 국기 + 국가 이름. 국가별로 모아 볼 수 있음
import { h, clear } from '../../core/dom.js';
import { t, formatDate } from '../../core/i18n.js';
import { avatar, displayName, flagBadge, spinner, emptyState, errorBox } from '../../core/ui.js';
import { countryName, countryOptions } from '../../core/countries.js';
import { friendlyError } from '../../core/errors.js';
import { listMembers } from './members.service.js';

function memberRow(m) {
  return h('a', { class: 'card member-row', href: `#/u/${encodeURIComponent(m.username)}` },
    avatar(m, 44),
    h('span', { class: 'member-info' },
      h('strong', null, displayName(m)),
      h('span', { class: 'member-country muted small' },
        m.country ? [flagBadge(m.country), ' ', countryName(m.country)] : t('members.noCountry'))),
    h('span', { class: 'muted small member-date' }, t('members.joined', { date: formatDate(m.created_at) })));
}

export async function membersView({ root }) {
  let country = '';
  let page = 0;
  let loadId = 0;
  const list = h('div', { class: 'stack member-list' });
  const more = h('div', { class: 'center more-wrap' });
  const total = h('p', { class: 'muted small', role: 'status' });
  const sel = h('select', { class: 'select-sm', 'aria-label': t('members.byCountry') },
    h('option', { value: '' }, t('members.allCountries')),
    countryOptions().map((o) => h('option', { value: o.value }, o.label)));
  sel.addEventListener('change', () => { country = sel.value; reload(); });

  root.append(h('section', { class: 'stack' },
    h('section', { class: 'hero' }, h('h1', null, t('home.global')), h('p', null, t('members.sub'))),
    h('div', { class: 'toolbar' }, sel), total, list, more));

  async function load() {
    const mine = ++loadId;
    more.replaceChildren(spinner());
    try {
      const r = await listMembers({ country, page });
      if (mine !== loadId) return;
      if (page === 0) { clear(list); total.textContent = t('members.total', { n: r.total.toLocaleString() }); }
      if (page === 0 && !r.items.length) list.append(emptyState({ iconName: 'users', title: t('members.empty'), text: '' }));
      r.items.forEach((m) => list.append(memberRow(m)));
      more.replaceChildren(r.hasMore ? h('button', { class: 'btn btn-soft', type: 'button', onClick: () => { page += 1; load(); } }, t('common.loadMore')) : '');
    } catch (e) {
      if (mine === loadId) more.replaceChildren(errorBox(friendlyError(e), load));
    }
  }
  function reload() { page = 0; load(); }
  await load();
  return () => { loadId += 1; };
}
