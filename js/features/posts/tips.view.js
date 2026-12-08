// tips.view.js | "한국 생활 꿀팁" 게시판 (세부 카테고리 없음, 지역 구분 없음)
//   글쓰기/사진/댓글/좋아요/작성자 프로필은 기존 커뮤니티 코드(postCard, postForm, postDetail)를 그대로 재사용합니다.
import { h, icon, clear } from '../../core/dom.js';
import { t } from '../../core/i18n.js';
import { isLoggedIn } from '../../core/store.js';
import { spinner, emptyState, errorBox } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { TIP_WRITE_CATEGORY } from './categories.js';
import { listPosts, likedPostIds } from './posts.service.js';
import { postCard } from './postCard.js';

const writeHref = () => {
  const href = `#/posts/new?cat=${TIP_WRITE_CATEGORY}`;
  return isLoggedIn() ? href : `#/login?next=${encodeURIComponent(href)}`;
};

export function tipsView({ root }) {
  let page = 0;
  let loadId = 0;
  const seen = new Set();
  const list = h('div', { class: 'post-grid' });
  const more = h('div', { class: 'center more-wrap' });
  const status = h('div');

  async function fetchPage(reset) {
    const my = ++loadId;
    more.replaceChildren(spinner());
    try {
      const { posts, hasMore } = await listPosts({ scope: 'tips', page });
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
          action: h('a', { class: 'btn btn-primary', href: writeHref() }, t('tips.write')),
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

  root.append(
    h('section', { class: 'hero tip-hero' }, h('h1', null, t('tips.title')), h('p', null, t('tips.text'))),
    h('div', { class: 'center more-wrap' }, h('a', { class: 'btn btn-primary', href: writeHref() }, icon('plus', 18), t('tips.write'))),
    status, list, more,
    isLoggedIn() && h('a', { class: 'fab', href: writeHref(), 'aria-label': t('tips.write') }, icon('plus', 26)));
  fetchPage(true);
  return () => { loadId += 1; };
}
