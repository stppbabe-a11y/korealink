// tips.view.js | "한국 생활 꿀팁" 메인(6개 카테고리 카드) + 카테고리별 글 목록
//   글쓰기/사진/댓글/좋아요/작성자 프로필은 기존 커뮤니티 코드(postCard, postForm, postDetail)를 그대로 재사용합니다.
import { h, icon, clear } from '../../core/dom.js';
import { t } from '../../core/i18n.js';
import { isLoggedIn } from '../../core/store.js';
import { spinner, emptyState, errorBox } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { TIP_CATEGORIES, TIP_REGIONS, isTip, tipArt } from './categories.js';
import { listPosts, likedPostIds } from './posts.service.js';
import { postCard } from './postCard.js';

const tipKey = (c) => c.replace('tip_', '');
const writeHref = (cat) => {
  const href = `#/posts/new${cat ? `?cat=${cat}` : '?cat=tip_transport'}`;
  return isLoggedIn() ? href : `#/login?next=${encodeURIComponent(href)}`;
};

export function tipsHubView({ root }) {
  root.append(
    h('section', { class: 'hero' }, h('h1', null, t('tips.title')), h('p', null, t('tips.text'))),
    h('div', { class: 'tip-grid' }, TIP_CATEGORIES.map((c) =>
      h('a', { class: 'tip-card', href: `#/tips/${c}` },
        h('img', { src: tipArt(c), alt: '', width: 72, height: 72, loading: 'lazy', decoding: 'async' }),
        h('span', { class: 'tip-text' }, h('strong', null, t(`cat.${c}`)), h('span', null, t(`tips.desc_${tipKey(c)}`)))))),
    h('div', { class: 'center more-wrap' },
      h('a', { class: 'btn btn-soft', href: '#/tips/all' }, t('tips.all')),
      ' ', h('a', { class: 'btn btn-primary', href: writeHref('') }, icon('plus', 18), t('tips.write'))));
}

export function tipsListView({ root, params, query }) {
  const cat = isTip(params.cat) ? params.cat : '';            // 'all' 또는 잘못된 값 = 꿀팁 전체
  let region = ['other', ...TIP_REGIONS].includes(query.get('region')) ? query.get('region') : '';
  let page = 0;
  let loadId = 0;
  const seen = new Set();
  const list = h('div', { class: 'post-grid' });
  const more = h('div', { class: 'center more-wrap' });
  const status = h('div');
  const chips = h('div', { class: 'chips-row region-chips', role: 'group', 'aria-label': t('region.label') });

  function paintChips() {
    const items = [['', t('region.all')], ...TIP_REGIONS.map((r) => [r, t(`region.${r}`)]), ['other', t('cat.other')]];
    chips.replaceChildren(...items.map(([id, label]) => h('button', {
      class: `chip${id === region ? ' active' : ''}`, type: 'button', 'aria-pressed': id === region ? 'true' : 'false',
      onClick: () => { region = id; paintChips(); reload(); },
    }, label)));
  }

  async function fetchPage(reset) {
    const my = ++loadId;
    more.replaceChildren(spinner());
    try {
      const { posts, hasMore } = await listPosts({ category: cat, scope: 'tips', region, page });
      if (my !== loadId) return;
      const liked = await likedPostIds(posts.map((p) => p.id));
      if (my !== loadId) return;
      clear(status);
      if (reset) { clear(list); seen.clear(); }
      for (const p of posts) {
        if (seen.has(p.id)) continue;
        seen.add(p.id);
        list.append(postCard(p, { liked: liked.has(p.id) }));
      }
      if (seen.size === 0) {
        status.replaceChildren(emptyState({
          title: t('tips.empty'),
          action: h('a', { class: 'btn btn-primary', href: writeHref(cat) }, t('tips.write')),
        }));
      }
      more.replaceChildren(hasMore
        ? h('button', { class: 'btn btn-soft', onClick: () => { page += 1; fetchPage(false); } }, t('common.loadMore'))
        : '');
    } catch (ex) {
      if (my !== loadId) return;
      more.replaceChildren();
      if (seen.size === 0) clear(list);
      status.replaceChildren(errorBox(friendlyError(ex), () => fetchPage(reset)));
    }
  }
  function reload() { page = 0; fetchPage(true); }

  root.append(
    h('a', { class: 'back-link', href: '#/tips' }, icon('back', 18), t('common.back')),
    h('section', { class: 'hero tip-hero' },
      cat && h('img', { src: tipArt(cat), alt: '', width: 64, height: 64 }),
      h('h1', null, cat ? t(`cat.${cat}`) : t('tips.all')),
      h('p', null, cat ? t(`tips.desc_${tipKey(cat)}`) : t('tips.text'))),
    chips, status, list, more,
    isLoggedIn() && h('a', { class: 'fab', href: writeHref(cat), 'aria-label': t('tips.write') }, icon('plus', 26)));
  paintChips();
  reload();
  return () => { loadId += 1; };
}
