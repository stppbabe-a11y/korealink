// signupSource.js | 새로 가입한 회원에게 "어떻게 알게 됐나요?"를 한 번 묻습니다. (SQL 038)
//   물어볼지는 서버가 정합니다. 038 을 실행하기 전이면 조용히 건너뜁니다.
import { sb } from '../../core/supabase.js';
import { h } from '../../core/dom.js';
import { t } from '../../core/i18n.js';
import { on, userId, isLoggedIn } from '../../core/store.js';
import { openDialog, toast } from '../../core/ui.js';
import { friendlyError } from '../../core/errors.js';

export const SOURCES = ['youtube', 'search', 'friend', 'reddit', 'social', 'other'];
let checkedUser = null;

async function check() {
  if (!isLoggedIn() || checkedUser === userId()) return;
  checkedUser = userId();
  const { data, error } = await sb.rpc('should_ask_signup_source');
  if (error || data !== true) return;

  let dlg;
  const buttons = [];
  const choose = async (source) => {
    buttons.forEach((b) => { b.disabled = true; });
    const { error: e } = await sb.rpc('set_signup_source', { p_source: source });
    if (e) { toast(friendlyError(e), 'error'); buttons.forEach((b) => { b.disabled = false; }); return; }
    dlg.close('ok');
  };
  const btn = (source, cls) => {
    const b = h('button', { class: `btn ${cls} btn-block`, type: 'button', onClick: () => choose(source) }, t(`signup.${source}`));
    buttons.push(b);
    return b;
  };
  dlg = openDialog(h('div', { class: 'dialog-body stack' },
    h('h2', null, t('signup.title')),
    h('p', { class: 'muted small' }, t('signup.sub')),
    SOURCES.map((s) => btn(s, 'btn-outline')),
    btn('skip', 'btn-text')));
}

export function startSignupSource() {
  const run = () => { check().catch((e) => console.warn('[signup] source check failed', e)); };
  on('auth', run);
  run();
}
