// translate.button.js | "번역" 버튼 (글/댓글/모임 설명 아래에 붙임). 누르면 내 앱 언어로 번역해 보여 주고, 다시 누르면 원문으로 돌아갑니다.
import { h, icon } from '../../core/dom.js';
import { t, getLang } from '../../core/i18n.js';
import { isLoggedIn } from '../../core/store.js';
import { toast } from '../../core/ui.js';
import { translateItem } from './translate.service.js';

// 눈으로 봐도 이미 내 언어인 글(예: 한국어 앱에서 한글 글)은 버튼을 숨깁니다. 애매하면 보여 주고, 서버가 최종 판단합니다.
function likelySame(text, lang) {
  const n = (re) => (text.match(re) ?? []).length;
  const letters = n(/\p{L}/gu) || 1;
  if (lang === 'ko') return n(/[가-힯]/g) / letters > 0.5;
  if (lang === 'ja') return n(/[぀-ヿ]/g) > 0;
  if (lang === 'zh' || lang === 'zh-TW') return n(/[一-鿿]/g) / letters > 0.5 && n(/[぀-ヿ]/g) === 0;
  if (lang === 'th') return n(/[฀-๿]/g) / letters > 0.5;
  if (lang === 'ru') return n(/[Ѐ-ӿ]/g) / letters > 0.5;
  return false;
}

// translateButton({ kind: 'post'|'comment'|'meetup', id, body: 본문 요소, title: 제목 요소(선택) })
export function translateButton({ kind, id, body, title = null }) {
  const lang = getLang();
  if (!isLoggedIn() || !body || likelySame(`${title?.textContent ?? ''}\n${body.textContent}`, lang)) return null;
  const orig = { title: title?.textContent ?? '', body: body.textContent };
  let tr = null, showing = false, busy = false;
  const label = h('span', null, t('translate.btn'));
  const btn = h('button', { class: 'btn btn-text btn-sm translate-btn', type: 'button', 'aria-pressed': 'false' }, icon('globe', 16), label);
  const paint = () => {
    if (title) title.textContent = showing ? (tr.title ?? orig.title) : orig.title;
    body.textContent = showing ? tr.body : orig.body;
    label.textContent = showing ? t('translate.original') : t('translate.btn');
    btn.setAttribute('aria-pressed', showing ? 'true' : 'false');
  };
  btn.addEventListener('click', async () => {
    if (busy) return;
    if (tr) { showing = !showing; paint(); return; }
    busy = true; btn.disabled = true; label.textContent = t('translate.loading');
    const res = await translateItem(kind, id, lang);
    busy = false; btn.disabled = false;
    if (res.status === 'ok') { tr = res; showing = true; paint(); return; }
    label.textContent = t('translate.btn');
    if (res.status === 'same') { toast(t('translate.same')); btn.remove(); }
    else if (res.status === 'limit') toast(t('translate.limit'), 'error');
    else if (res.status === 'not_configured') toast(t('translate.notReady'), 'error');
    else toast(t('translate.fail') + (res.message ? ` (${res.message})` : ''), 'error');
  });
  return btn;
}
