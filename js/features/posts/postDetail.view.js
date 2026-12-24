// postDetail.view.js | 글 상세 (사진 갤러리 / 좋아요 / 수정·삭제 / 신고 / 댓글)
import { h, icon } from '../../core/dom.js';
import { t, timeAgo, formatStamp } from '../../core/i18n.js';
import { userId, isAdmin, isLoggedIn } from '../../core/store.js';
import { avatar, nameWithFlag, confirmDialog, openDialog, openPhotoViewer, toast, errorBox } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { navigate } from '../../core/router.js';
import { isTip } from './categories.js';
import { likeButton } from './likeButton.js';
import { getPost, likedPostIds, setPostLike, deletePost, imageUrl, recordView, fetchViewCount } from './posts.service.js';
import { stars } from './rating.js';
import { openMapChooser } from '../map/mapChooser.js';
import { commentSection } from '../comments/comments.view.js';
import { openReportDialog } from '../reports/reportDialog.js';
import { blockButton } from '../blocks/blocks.ui.js';
import { translateButton } from '../translate/translate.button.js';

export async function postDetailView({ root, params }) {
  const post = await getPost(params.id);
  if (!post) {
    root.append(errorBox(t('post.notFound')));
    return;
  }
  const liked = isLoggedIn() ? (await likedPostIds([post.id])).has(post.id) : false;
  const mine = post.author_id === userId();

  // 사진: 크게, 위에서 아래로 한 장씩 (제일 밑에 설명). 눌러서 더 크게 볼 수도 있음
  const gallery = post.images.length > 0 && h('div', { class: 'gallery' },
    post.images.map((path, i) => {
      const src = imageUrl(path);
      return h('button', { class: 'gallery-item', type: 'button', 'aria-label': `${t('post.photos')} ${i + 1}`,
        onClick: () => openPhotoViewer(post.images.map((x) => imageUrl(x)), i, post.title) },
        h('img', { src, alt: '', loading: i === 0 ? 'eager' : 'lazy', decoding: 'async' }));
    }));

  // 장소 (있을 때만): 글자로 표시, 누르면 네이버/카카오/구글/OSM 선택창 (모임과 동일)
  const placeBlock = post.place_name && h('div', { class: 'md-fact post-place' }, icon('pin', 20), h('div', null,
    h('button', { class: 'place-link', type: 'button', onClick: () => openMapChooser({ lat: post.lat, lng: post.lng, name: post.place_name }) }, post.place_name, ' ', icon('external', 14)),
    h('small', { class: 'muted' }, t('meet.placeTap'))));

  const commentCount = h('span', null, String(post.comment_count));
  const fmtViews = (n) => t('home.viewsN', { n: Number(n ?? 0).toLocaleString() });
  const viewCount = h('span', { class: 'stat view-stat', title: t('post.views') }, fmtViews(post.view_count));
  recordView(post.id).then(async (sent) => {            // 조회수 +1 (하루 한 번, 실패해도 무시) 후 숫자 갱신
    if (!sent) return;
    const n = await fetchViewCount(post.id).catch(() => null);
    if (n != null) viewCount.textContent = fmtViews(n);
  });
  async function sharePost() {
    const url = location.href;
    try {
      if (navigator.share) await navigator.share({ title: post.title, url });
      else { await navigator.clipboard.writeText(url); toast(t('meet.linkCopied'), 'success'); }
    } catch { /* 사용자가 공유를 취소한 경우 */ }
  }
  const tools = [
    mine && h('a', { class: 'btn btn-soft btn-sm', href: `#/posts/${post.id}/edit` }, icon('edit', 16), t('common.edit')),
    (mine || isAdmin()) && h('button', { class: 'btn btn-soft btn-sm danger', type: 'button', onClick: remove }, icon('trash', 16), t('common.delete')),
    !mine && isLoggedIn() && h('button', { class: 'btn btn-text btn-sm', type: 'button', onClick: () => openReportDialog('post', post.id) }, icon('flag', 16), t('report.title')),
    !mine && isLoggedIn() && post.author && blockButton(post.author)].filter(Boolean);
  const actions = h('div', { class: 'post-actions-wrap' },
    h('div', { class: 'post-actions' },
      likeButton({ liked, count: post.like_count, size: 22, toggle: (v) => setPostLike(post.id, v) }),
      h('span', { class: 'stat', title: t('post.comments') }, icon('comment', 22), commentCount),
      h('button', { class: 'share-btn', type: 'button', 'aria-label': t('meet.share'), title: t('meet.share'), onClick: sharePost }, icon('share', 22)),
      h('span', { class: 'spacer' }),
      viewCount),
    tools.length > 0 && h('div', { class: 'post-tools' }, tools));

  const backHref = isTip(post.category) ? '#/tips' : '#/explore';

  async function remove() {
    if (!(await confirmDialog(t('post.deleteConfirm'), { danger: true, confirmText: t('common.delete') }))) return;
    try {
      await deletePost(post);
      toast(t('common.deleted'), 'success');
      navigate(backHref);
    } catch (ex) { toast(friendlyError(ex), 'error'); }
  }

  const titleEl = h('h1', null, post.title);
  const bodyEl = h('p', { class: 'post-body' }, post.body);
  root.append(
    h('a', { class: 'back-link', href: backHref }, icon('back', 18), t('common.back')),
    h('article', { class: 'card post-detail' },
      h('div', { class: 'chips-row' },
        h('span', { class: 'badge' }, isTip(post.category) ? t('tips.title') : t(`cat.${post.category}`)),
        post.region && h('span', { class: 'badge badge-soft' }, t(`region.${post.region}`)),
        post.area && h('span', { class: 'badge badge-soft' }, icon('pin', 12), post.area),
        post.is_hidden && h('span', { class: 'badge badge-warn' }, t('post.hidden'))),
      titleEl,
      post.rating && h('div', { class: 'detail-rating' }, stars(post.rating, { size: 20 })),
      h('a', { class: 'author author-lg', href: `#/u/${encodeURIComponent(post.author?.username ?? '')}` },
        avatar(post.author, 40),
        h('span', { class: 'author-text' },
          h('strong', null, nameWithFlag(post.author)),
          h('span', { class: 'muted small' }, `${timeAgo(post.created_at)} · ${formatStamp(post.created_at)}`))),
      gallery,                                                     // 사진 (크게, 세로로 스크롤)
      bodyEl,                                                      // 설명은 사진 맨 밑. 글자로만 표시, 줄바꿈은 CSS(white-space)로 처리
      translateButton({ kind: 'post', id: post.id, title: titleEl, body: bodyEl }),
      placeBlock,
      actions),
    commentSection(post.id, { onTotal: (n) => { commentCount.textContent = String(n); } }));
}
