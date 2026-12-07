// reviews.view.js | 모임 상세 아래 "후기 & 사진" 영역 (모임 시작 시각이 지난 뒤)
//   쓰기: 방장 / 참여 확정자만, 1인 1후기(글 500자, 사진 최대 3장). 읽기: 누구나.
import { h, icon, clear } from '../../core/dom.js';
import { t, formatDate } from '../../core/i18n.js';
import { userId, isLoggedIn, isAdmin } from '../../core/store.js';
import { avatar, nameWithFlag, toast, spinner, confirmDialog, openDialog } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { imageUrl, validateImageFiles } from '../posts/posts.service.js';
import * as svc from './reviews.service.js';

const DAY = 86400000;
const WRITE_DAYS = 30;     // 서버 규칙과 같은 기간 (모임 시작 후 30일)

function errText(ex) {
  const m = String(ex?.message ?? '');
  if (/review_not_member/.test(m)) return t('meet.rv.onlyMembers');
  if (/review_closed|review_not_yet/.test(m)) return t('meet.rv.closed');
  if (/duplicate key|23505/.test(m) || ex?.code === '23505') return t('meet.rv.already');
  return friendlyError(ex);
}

function openPhoto(path) {
  openDialog(h('div', { class: 'lightbox' },
    h('img', { src: imageUrl(path), alt: '', onClick: (e) => e.target.closest('dialog').close('cancel') }),
    h('button', { class: 'btn btn-soft', type: 'button', onClick: (e) => e.target.closest('dialog').close('cancel') }, t('common.close'))));
}

export function reviewsSection(init) {
  let { meetup, isHost, isJoined } = init;
  const me = userId();
  const root = h('section', { class: 'card stack mm-reviews' });
  let reviews = [];
  let loaded = false;
  const urls = [];                                  // 미리보기 주소(나중에 반드시 해제)
  const revoke = () => { while (urls.length) URL.revokeObjectURL(urls.pop()); };

  const withinWindow = () => Date.now() <= new Date(meetup.starts_at).getTime() + WRITE_DAYS * DAY;
  const canWrite = () => isLoggedIn() && (isHost || isJoined) && withinWindow() && !reviews.some((r) => r.author_id === me);

  // ---------- 작성 폼 ----------
  function form() {
    let files = [];
    const ta = h('textarea', { rows: 3, maxlength: svc.REVIEW_MAX_CHARS, placeholder: t('meet.rv.placeholder'), 'aria-label': t('meet.rv.placeholder'), required: true });
    const previews = h('div', { class: 'thumbs' });
    const picker = h('input', { type: 'file', accept: 'image/jpeg,image/png,image/webp,image/heic,image/heif', multiple: true, hidden: true, 'aria-hidden': 'true', tabindex: -1 });
    const addBtn = h('button', { class: 'thumb thumb-add', type: 'button', onClick: () => picker.click(), 'aria-label': t('meet.rv.addPhoto') },
      icon('image', 24), h('span', null, t('meet.rv.addPhoto')));
    const submit = h('button', { class: 'btn btn-primary', type: 'submit' }, t('meet.rv.post'));
    const err = h('p', { class: 'form-error', role: 'alert', hidden: true });
    const setErr = (msg) => { err.textContent = msg || ''; err.hidden = !msg; };

    function paintThumbs() {
      revoke();
      clear(previews);
      for (const f of files) {
        const u = URL.createObjectURL(f); urls.push(u);
        previews.append(h('div', { class: 'thumb' }, h('img', { src: u, alt: '' }),
          h('button', { class: 'thumb-x', type: 'button', 'aria-label': t('common.remove'), onClick: () => { files = files.filter((x) => x !== f); paintThumbs(); } }, icon('x', 14))));
      }
      if (files.length < svc.REVIEW_MAX_PHOTOS) previews.append(addBtn);
    }
    picker.addEventListener('change', () => {
      setErr('');
      const picked = [...picker.files]; picker.value = '';
      if (files.length + picked.length > svc.REVIEW_MAX_PHOTOS) return setErr(t('post.maxPhotos', { n: svc.REVIEW_MAX_PHOTOS }));
      try { validateImageFiles(picked, 0); } catch (ex) { return setErr(friendlyError(ex)); }
      files = [...files, ...picked]; paintThumbs();
    });

    const el = h('form', { class: 'stack rv-form' },
      h('p', { class: 'muted small' }, t('meet.rv.intro')), ta, previews, picker, err, submit);
    el.addEventListener('submit', async (e) => {
      e.preventDefault(); setErr('');
      const body = ta.value.trim();
      if (!body) return setErr(t('meet.rv.placeholder'));
      submit.disabled = true;
      try {
        const row = await svc.createReview(meetup.id, body, files);
        reviews = [row, ...reviews];
        toast(t('meet.rv.posted'), 'success');
        paint();
      } catch (ex) { setErr(errText(ex)); submit.disabled = false; }
    });
    paintThumbs();
    return el;
  }

  // ---------- 후기 카드 ----------
  async function remove(r) {
    const mine = r.author_id === me;
    if (!(await confirmDialog(t('meet.rv.deleteConfirm'), { title: t('meet.rv.delete'), danger: true }))) return;
    try { await svc.deleteReview(r, mine); reviews = reviews.filter((x) => x.id !== r.id); paint(); }
    catch (ex) { toast(errText(ex), 'error'); }
  }
  function card(r) {
    const canDelete = r.author_id === me || isHost || isAdmin();
    return h('article', { class: 'rv-card' },
      h('div', { class: 'rv-head' },
        h('a', { class: 'person', href: `#/u/${encodeURIComponent(r.author?.username ?? '')}` }, avatar(r.author, 32), h('span', { class: 'person-name' }, nameWithFlag(r.author))),
        h('span', { class: 'muted small' }, formatDate(r.created_at))),
      h('p', { class: 'rv-body' }, r.body),
      r.images?.length > 0 && h('div', { class: 'rv-photos' }, r.images.map((path) =>
        h('button', { class: 'rv-photo', type: 'button', 'aria-label': t('post.photos'), onClick: () => openPhoto(path) },
          h('img', { src: imageUrl(path, { thumb: true }), alt: '', loading: 'lazy', decoding: 'async' })))),
      canDelete && h('button', { class: 'btn btn-text btn-sm danger', type: 'button', onClick: () => remove(r) }, icon('trash', 14), t('meet.rv.delete')));
  }

  function paint() {
    revoke();
    root.replaceChildren(
      h('h2', null, icon('image', 20), ' ', t('meet.rv.title')),
      canWrite() && form(),
      reviews.length ? h('div', { class: 'stack' }, reviews.map(card)) : h('p', { class: 'muted' }, t('meet.rv.none')));
  }

  root.append(spinner());
  svc.listReviews(meetup.id).then((rows) => { reviews = rows; loaded = true; paint(); })
    .catch((ex) => { console.warn('[reviews] load failed', ex); root.replaceChildren(h('p', { class: 'muted' }, t('err.generic'))); });
  // 방장/참여 상태가 바뀌었을 때만 다시 그림 (후기는 서버에서 다시 받지 않음)
  function update(next) {
    const before = canWrite();
    meetup = next.meetup; isHost = next.isHost; isJoined = next.isJoined;
    if (loaded && canWrite() !== before) paint();
  }
  return { el: root, destroy: revoke, update };
}
