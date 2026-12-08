// postForm.view.js | 글 쓰기 / 글 고치기 화면 (사진 최대 6장)
import { REGION_IDS, guessRegionFromText } from '../../core/regions.js';
import { h, icon, clear } from '../../core/dom.js';
import { t } from '../../core/i18n.js';
import { field, formError, runBusy } from '../../core/form.js';
import { toast, spinner, errorBox } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';
import { navigate } from '../../core/router.js';
import { userId } from '../../core/store.js';
import { CATEGORIES, TIP_WRITE_CATEGORY, TIP_REGIONS, isTip, isCategory } from './categories.js';
import { MAX_IMAGES, createPost, updatePost, getPost, validateImageFiles, imageUrl } from './posts.service.js';
import { ratingInput } from './rating.js';

export function newPostView(ctx) { return renderForm(ctx, null); }   // #/posts/new?cat=tip_life 처럼 열면 꿀팁 글쓰기

export async function editPostView(ctx) {
  const post = await getPost(ctx.params.id);
  // 내 글이 아니면 수정 화면 자체를 열지 않음 (서버도 어차피 거절함)
  if (!post || post.author_id !== userId()) {
    ctx.root.replaceChildren(errorBox(t('err.forbidden')));
    return;
  }
  return renderForm(ctx, post);
}

function renderForm({ root, query }, post) {
  const editing = !!post;
  const preset = query?.get('cat') ?? '';
  const tipMode = post ? isTip(post.category) : isTip(preset);      // 꿀팁 글: 카테고리는 꿀팁 6개, 지역은 서울/부산/인천/기타
  const firstCat = tipMode ? (post?.category ?? TIP_WRITE_CATEGORY) : (isCategory(preset) ? preset : 'sightseeing');   // 꿀팁은 세부 카테고리 없음
  const title = field({ label: t('post.title'), name: 'title', required: true, minlength: 1, maxlength: 120, value: post?.title ?? '' });
  const category = field({ label: t('post.category'), name: 'category', optionalMark: false, type: 'select', value: post?.category ?? firstCat,
    options: CATEGORIES.map((c) => ({ value: c, label: t(`cat.${c}`) })) });
  const regionOptions = tipMode
    ? [...TIP_REGIONS.map((r) => ({ value: r, label: t(`region.${r}`) })), { value: '', label: t('cat.other') }]
    : [{ value: '', label: t('region.select') }, ...REGION_IDS.map((r) => ({ value: r, label: t(`region.${r}`) }))];
  const region = field({ label: t('region.label'), name: 'region', optionalMark: false, type: 'select', value: tipMode && !TIP_REGIONS.includes(post?.region) ? '' : (post?.region ?? ''), options: regionOptions });
  let regionTouched = !!post?.region;
  region.input.addEventListener('change', () => { regionTouched = true; });
  const body = field({ label: t('post.body'), name: 'body', type: 'textarea', required: true, minlength: 1, maxlength: 5000, rows: 8,
    value: post?.body ?? '', placeholder: tipMode ? t('tips.bodyPlaceholder') : t('post.bodyPlaceholder') });
  const err = formError();

  // 사진 상태: 기존 사진(유지할 것) + 새로 고른 파일
  let items = [...(post?.images ?? [])];     // 순서 그대로: 기존 사진(경로 글자) 또는 새 파일(File)
  const urls = new Map();                 // File -> 미리보기 주소 (나중에 반드시 해제)
  const previews = h('div', { class: 'thumbs' });
  const picker = h('input', { type: 'file', accept: 'image/jpeg,image/png,image/webp,image/heic,image/heif', multiple: true, hidden: true });
  const addBtn = h('button', { class: 'thumb thumb-add', type: 'button', 'aria-label': t('post.addPhotos'), onClick: () => picker.click() },
    icon('image', 24), h('span', null, t('post.addPhotos')));

  function move(i, d) {
    const j = i + d;
    if (j < 0 || j >= items.length) return;
    [items[i], items[j]] = [items[j], items[i]];
    renderThumbs();
  }
  function renderThumbs() {
    clear(previews);
    items.forEach((it, i) => {
      const isFile = typeof it !== 'string';
      if (isFile && !urls.has(it)) urls.set(it, URL.createObjectURL(it));
      previews.append(thumb(isFile ? urls.get(it) : imageUrl(it, { thumb: true }), i, () => {
        if (isFile) { URL.revokeObjectURL(urls.get(it)); urls.delete(it); }
        items = items.filter((x) => x !== it); renderThumbs();
      }));
    });
    if (items.length < MAX_IMAGES) previews.append(addBtn);
  }
  function thumb(src, i, onRemove) {
    return h('div', { class: 'thumb' },
      h('img', { src, alt: '', draggable: false }),
      h('span', { class: 'thumb-no' }, String(i + 1)),
      h('button', { class: 'thumb-x', type: 'button', 'aria-label': t('common.remove'), onClick: onRemove }, icon('x', 14)),
      items.length > 1 && h('div', { class: 'thumb-move' },
        h('button', { type: 'button', 'aria-label': t('post.moveLeft'), disabled: i === 0, onClick: () => move(i, -1) }, '◀'),
        h('button', { type: 'button', 'aria-label': t('post.moveRight'), disabled: i === items.length - 1, onClick: () => move(i, 1) }, '▶')));
  }
  picker.addEventListener('change', () => {
    err.set('');
    const picked = [...picker.files];
    picker.value = '';
    try {
      validateImageFiles(picked, items.length);
      items = [...items, ...picked];
      renderThumbs();
    } catch (ex) {
      err.set(ex.message === 'image_count' ? t('post.maxPhotos', { n: MAX_IMAGES }) : friendlyError(ex));
    }
  });

  // ---- 장소: 이름이나 주소를 글자로 적기만 합니다 (모임과 동일). 글 화면에서 누르면 네이버/카카오/구글/OSM 으로 검색해 열림 ----
  const place = field({ label: '', name: 'place', maxlength: 150, value: post?.place_name ?? '', placeholder: tipMode ? '' : t('post.placePlaceholder') });
  place.input.addEventListener('input', () => {
    const g = guessRegionFromText(place.input.value);
    if (g && !regionTouched && (!tipMode || TIP_REGIONS.includes(g))) region.input.value = g;            // 주소에 시·도 이름이 있으면 지역 추천 (직접 고른 적이 없을 때만)
  });
  // 글자를 바꾸지 않았다면 기존 좌표는 유지, 바꿨다면 좌표는 비움 / 비워 두면 장소 없음
  const readPlace = () => {
    const name = place.input.value.trim();
    if (!name) return null;
    const same = post?.place_name === name;
    return { place_name: name, lat: same ? (post.lat ?? null) : null, lng: same ? (post.lng ?? null) : null };
  };

  // ---- 별점 (글쓴이가 직접 줌, 선택) ----
  const rating = ratingInput(post?.rating ?? null);
  const ratingField = h('div', { class: 'field' }, h('label', null, t('post.rating')),
    rating.el, h('p', { class: 'hint' }, t('post.ratingHint')));

  const form = h('form', { class: 'stack card form-card' },
    h('h1', null, editing ? t('post.editTitle') : t('post.newTitle')),
    title.root, !tipMode && category.root, !tipMode && region.root, body.root,
    h('div', { class: 'field' }, h('label', { for: place.input.id }, t('post.place'), tipMode && h('span', { class: 'optional' }, ` (${t('common.optional')})`)),
      place.input, !tipMode && h('p', { class: 'hint' }, t('post.placeHint'))),     // 꿀팁: 장소는 (선택), 예시 문구 없음
    !tipMode && ratingField,
    h('div', { class: 'field' }, h('label', null, t('post.photos'), h('span', { class: 'optional' }, ` (${t('common.optional')})`)),
      previews, picker, h('p', { class: 'hint' }, t('post.photoHint', { n: MAX_IMAGES }))),
    err.el,
    h('div', { class: 'actions' },
      h('a', { class: 'btn btn-ghost', href: editing ? `#/posts/${post.id}` : (tipMode ? '#/tips' : '#/explore') }, t('common.cancel')),
      h('button', { class: 'btn btn-primary', type: 'submit' }, editing ? t('common.save') : t('post.publish'))));

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    err.set('');
    const values = {
      title: title.input.value.trim(), body: body.input.value.trim(),
      category: tipMode ? firstCat : category.input.value, region: tipMode ? '' : region.input.value, area: post?.area ?? '',
      place: readPlace(), rating: tipMode ? (post?.rating ?? null) : rating.get(),
    };
    if (values.title.length < 1 || values.body.length < 1) return err.set(t('post.tooShort'));
    try {
      const result = await runBusy(form, async () => {
        if (!editing) return { id: await createPost({ ...values, files: items }), changed: true };
        return { id: post.id, changed: await updatePost(post, { ...values, items }) };
      });
      if (!result.changed) toast(t('common.nothingChanged'));
      else toast(editing ? t('common.saved') : t('post.published'), 'success');
      navigate(`#/posts/${result.id}`);
    } catch (ex) {
      err.set(friendlyError(ex));
    }
  });

  root.append(form);
  renderThumbs();
  return () => { for (const u of urls.values()) URL.revokeObjectURL(u); urls.clear(); };
}
