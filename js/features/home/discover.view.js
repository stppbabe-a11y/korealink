// discover.view.js | 둘러보기(홈)의 3가지 카드: 실시간 TOP5 여행지 / 내 주변 여행지&모임 / 인기 여행지
import { h, icon } from '../../core/dom.js';
import { t, formatDateTime } from '../../core/i18n.js';
import { state } from '../../core/store.js';
import { spinner } from '../../core/ui.js';
import { REGION_IDS, guessRegion, regionOptions } from '../../core/regions.js';
import { imageUrl } from '../posts/posts.service.js';
import { boardData, nearData } from './discover.service.js';

const searchHref = (name) => `#/explore?q=${encodeURIComponent(name)}`;

// 조회수 TOP5: 글 제목을 보여 주고, 누르면 그 글로 이동
function postRow(p, i) {
  return h('a', { class: 'dc-row', href: `#/posts/${p.id}` },
    h('span', { class: 'dc-rank' }, String(i + 1)),
    h('span', { class: 'dc-thumb' }, p.cover
      ? h('img', { src: imageUrl(p.cover, { thumb: true }), alt: '', loading: 'lazy', decoding: 'async', onError: (e) => e.target.remove() })
      : icon('eye', 18)),
    h('span', { class: 'dc-name' }, p.title),
    h('span', { class: 'dc-count' }, t('home.viewsN', { n: p.views })));
}

function placeRow(p, i) {
  return h('a', { class: 'dc-row', href: searchHref(p.name) },
    h('span', { class: 'dc-rank' }, String(i + 1)),
    h('span', { class: 'dc-thumb' }, p.cover
      ? h('img', { src: imageUrl(p.cover, { thumb: true }), alt: '', loading: 'lazy', decoding: 'async', onError: (e) => e.target.remove() })
      : icon('pin', 18)),
    h('span', { class: 'dc-name' }, p.name),
    h('span', { class: 'dc-count' }, p.views != null ? t('home.viewsN', { n: p.views }) : t('home.postsN', { n: p.posts })));
}

const cardHead = (iconName, title, extra) => h('div', { class: 'dc-head' },
  h('h2', null, icon(iconName, 22), title), extra || null);

function boardCard({ iconName, title, list, emptyKey, extra, row = placeRow }) {
  return h('div', { class: 'card dc-card' }, cardHead(iconName, title, extra),
    list.length ? h('div', { class: 'dc-list' }, list.map(row)) : h('p', { class: 'muted dc-empty' }, t(emptyKey)));
}

// 내 주변: 지역 선택(기본 = 내가 정한 거주 지역) + "위치 보기"(기기 위치로 가장 가까운 지역 추천). 위치는 서버로 보내지 않고, 고른 "지역 이름"만 조회에 씁니다.
function nearCard() {
  const result = h('div', { class: 'dc-near-result' });
  const msg = h('p', { class: 'muted small dc-msg', role: 'status' });
  const select = h('select', { class: 'dc-select', 'aria-label': t('home.nearPick') }, regionOptions({ includeEmpty: true }));
  const resRegion = state.profile?.residence_region;
  let seq = 0;

  async function load(region) {
    const mine = ++seq;
    if (!REGION_IDS.includes(region)) { result.replaceChildren(); return; }
    result.replaceChildren(spinner());
    try {
      const d = await nearData(region);
      if (mine !== seq) return;
      const blocks = [];
      if (d.places.length) blocks.push(h('h3', { class: 'dc-sub' }, t('home.nearPlaces')), h('div', { class: 'dc-list' }, d.places.map(placeRow)));
      if (d.meetups.length) {
        blocks.push(h('h3', { class: 'dc-sub' }, t('home.nearMeetups')),
          h('div', { class: 'dc-list' }, d.meetups.map((m) => h('a', { class: 'dc-row', href: `#/meetups/${m.id}` },
            h('span', { class: 'dc-thumb' }, icon('calendar', 18)),
            h('span', { class: 'dc-name' }, m.title),
            h('span', { class: 'dc-count' }, formatDateTime(m.starts_at))))));
      }
      result.replaceChildren(...(blocks.length ? blocks : [h('p', { class: 'muted dc-empty' }, t('home.nearNone'))]));
    } catch { if (mine === seq) result.replaceChildren(h('p', { class: 'muted dc-empty' }, t('err.generic'))); }
  }

  if (REGION_IDS.includes(resRegion)) { select.value = resRegion; load(resRegion); }
  select.addEventListener('change', () => { msg.textContent = ''; load(select.value); });

  const btn = h('button', { type: 'button', class: 'btn btn-primary btn-sm', onClick: () => {
    if (!navigator.geolocation) { msg.textContent = t('home.nearDenied'); return; }
    msg.textContent = t('home.nearBusy');
    navigator.geolocation.getCurrentPosition((pos) => {
      const r = guessRegion(pos.coords.latitude, pos.coords.longitude);
      if (!r) { msg.textContent = t('home.nearOutside'); return; }
      msg.textContent = ''; select.value = r; load(r);
    }, () => { msg.textContent = t('home.nearDenied'); }, { enableHighAccuracy: false, timeout: 8000, maximumAge: 600000 });
  } }, icon('pin', 16), t('home.nearBtn'));

  return h('div', { class: 'card dc-card' }, cardHead('pin', t('home.nearTitle')),
    h('p', { class: 'dc-text' }, t('home.nearText')),
    h('div', { class: 'dc-controls' }, select, btn), msg, result);
}

function searchRow(x, i) {
  return h('a', { class: 'dc-row', href: searchHref(x.term) },
    h('span', { class: 'dc-rank' }, String(i + 1)),
    h('span', { class: 'dc-name' }, x.term),
    h('span', { class: 'dc-count dc-people' }, icon('users', 14), String(x.searchers)));
}

export function discoverBoards() {
  const wrap = h('section', { class: 'home-sec dc-grid' });
  const live = h('div', { class: 'card dc-card' }, cardHead('activity', t('home.rtTitle')), spinner());
  const pop = h('div', { class: 'card dc-card' }, cardHead('search', t('home.searchTitle')), spinner());
  wrap.append(live, nearCard(), pop);
  boardData().then((d) => {
    live.replaceWith(boardCard({ iconName: 'activity', title: t('home.rtTitle'), list: d.live, emptyKey: 'home.rtEmpty', row: postRow,
      extra: h('span', { class: 'dc-range' }, t('home.rtRange')) }));
    pop.replaceWith(h('div', { class: 'card dc-card' }, cardHead('search', t('home.searchTitle')),
      d.searches.length ? h('div', { class: 'dc-list' }, d.searches.map(searchRow)) : h('p', { class: 'muted dc-empty' }, t('home.searchEmpty'))));
  }).catch(() => { live.remove(); pop.remove(); });
  return wrap;
}
