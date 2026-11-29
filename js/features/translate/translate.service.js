// translate.service.js | 번역 요청 (서버 함수 translate 가 번역하고 결과를 저장해 둡니다)
//   브라우저는 "무엇을(kind, id) 어느 언어로(lang)" 만 보냅니다. 글자는 서버가 DB에서 직접 읽어 번역합니다.
import { sb } from '../../core/supabase.js';

const memo = new Map();       // 한 번 받은 번역은 이 화면에서 다시 요청하지 않음

// 돌려주는 값: { status: 'ok'|'same'|'limit'|'not_configured'|'failed'|'unauthorized'|'error', title, body }
export async function translateItem(kind, id, lang) {
  const key = `${kind}:${id}:${lang}`;
  if (memo.has(key)) return memo.get(key);
  if (!sb) return { status: 'error' };
  try {
    const { data, error } = await sb.functions.invoke('hyper-service', { body: { kind, id, lang } });
    if (error) {
      const st = error.context?.status;
      let msg = '';
      try { const j = await error.context.json(); msg = j?.message ?? j?.error ?? ''; } catch { /* 본문 없음 */ }
      return { status: st === 401 ? 'unauthorized' : 'error', message: `http${st ?? '?'} ${msg}`.trim() };
    }
    const res = data ?? { status: 'error' };
    if (res.status === 'ok') memo.set(key, res);
    return res;
  } catch { return { status: 'error' }; }
}
