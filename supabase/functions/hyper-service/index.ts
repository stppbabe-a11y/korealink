// hyper-service | 하나의 서버 함수가 두 가지 일을 합니다 (Supabase Edge Function 이름: hyper-service)
//   1) 번역  : 요청에 kind/id/lang 이 있으면 → translateHandler  (글/댓글/모임 설명 번역, Cloudflare Workers AI)
//   2) 지도  : 요청에 post_id 가 있으면    → geocodeHandler   (글의 장소 글자를 좌표로 변환, 무료 OpenStreetMap 검색)
//   각 기능의 설명과 안전장치는 아래 각 부분의 주석을 보세요. (소스: translate/index.ts + geocode/index.ts 를 합친 파일)
// translate | 글/댓글/모임 설명을 내 언어로 번역해 줍니다 (Supabase Edge Function). 무료 한도 안에서 동작합니다.
//
//  ★ 번역 엔진: Cloudflare Workers AI (@cf/meta/m2m100-1.2b). Cloudflare 무료 한도(하루 10,000 뉴런) 안에서 사용합니다.
//  ★ 필요한 비밀값(Secrets, 앱 파일에 절대 넣지 마세요):  CF_ACCOUNT_ID , CF_AI_TOKEN   (SUPABASE_* 는 자동)
//  ★ 안전장치
//     - 로그인한 회원만 쓸 수 있습니다 (토큰으로 서버가 본인 확인).
//     - 브라우저가 보낸 "글자"를 번역하지 않고, 글 번호(id)로 DB에서 원문을 직접 읽어 번역합니다 → 아무 글이나 공짜 번역기로 못 씀.
//     - 숨김 처리된 글/댓글/모임은 번역하지 않습니다.
//     - 한 번 번역한 결과는 저장해서 다시 번역하지 않습니다. 새로 번역하는 건 회원당 하루 60번까지.
// deno-lint-ignore-file no-explicit-any
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';

// ---- 순수 계산 부분 (언어 추측, 긴 글 나누기): 네트워크/DB 를 쓰지 않습니다 ----
export const M2M: Record<string, string> = {
  en: 'english', ko: 'korean', ja: 'japanese', zh: 'chinese', 'zh-TW': 'chinese', es: 'spanish', fr: 'french',
  de: 'german', ru: 'russian', vi: 'vietnamese', th: 'thai', id: 'indonesian',
};
export const APP_LANGS = Object.keys(M2M);

// 글자 종류로 언어를 추측합니다. 라틴 글자 언어(영/스/프/독/베/인니)는 글쓴이의 앱 언어(hint)를 참고합니다.
export function detectLang(text: string, hint = ''): string {
  const c = (re: RegExp) => (text.match(re) ?? []).length;
  const hangul = c(/[가-힯]/g), kana = c(/[぀-ヿ]/g), han = c(/[一-鿿]/g);
  const thai = c(/[฀-๿]/g), cyr = c(/[Ѐ-ӿ]/g), latin = c(/[A-Za-zÀ-ɏḀ-ỿ]/g);
  const max = Math.max(hangul, kana + (kana ? han : 0), han, thai, cyr, latin);
  if (max === 0) return 'en';
  if (hangul === max) return 'ko';
  if (kana > 0 && kana + han === max) return 'ja';
  if (kana > 0 && kana >= han * 0.1 && han <= kana * 4) return 'ja';
  if (han === max) return 'zh';
  if (thai === max) return 'th';
  if (cyr === max) return 'ru';
  if (/[ăâđêôơưạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ]/i.test(text)) return 'vi';
  if (/[äöüß]/i.test(text)) return 'de';
  if (/[ñ¿¡]/i.test(text)) return 'es';
  if (/[àâçèêëîïôûùœ]/i.test(text)) return 'fr';
  return ['en', 'es', 'fr', 'de', 'vi', 'id'].includes(hint) ? hint : 'en';
}

// 번역 모델은 한 번에 짧은 글만 잘 처리하므로, 줄 단위로 나누고 긴 줄은 문장 부호에서 다시 나눕니다.
export function chunkText(text: string, max = 380): { parts: string[]; layout: (number | null)[] } {
  const parts: string[] = []; const layout: (number | null)[] = [];      // layout: 줄마다 parts 번호(빈 줄은 null)
  for (const line of text.replace(/\r\n?/g, '\n').split('\n')) {
    if (!line.trim()) { layout.push(null); continue; }
    const pieces: string[] = []; let cur = '';
    for (const s of line.split(/(?<=[.!?。！？…])\s*/u)) {
      if ((cur + ' ' + s).length > max && cur) { pieces.push(cur); cur = s; } else cur = cur ? cur + ' ' + s : s;
    }
    if (cur) pieces.push(cur);
    const out: string[] = [];
    for (const p of pieces) for (let i = 0; i < p.length; i += max) out.push(p.slice(i, i + max));    // 문장 부호가 없는 아주 긴 줄
    layout.push(parts.length); parts.push(out.join('\u0001'));          // 같은 줄의 조각은 \u0001 로 묶어 둠
  }
  const flat: string[] = []; const map: (number | null)[] = [];
  layout.forEach((p) => { if (p === null) map.push(null); else { map.push(flat.length); flat.push(parts[p]); } });
  return { parts: flat, layout: map };
}

// ---- 서버 함수 본체 ----

const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type',
  'access-control-allow-methods': 'POST, OPTIONS',
};
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...CORS, 'content-type': 'application/json' } });
const DAILY_LIMIT = 60;
const MAX_CHARS = 6000;
const MODEL = '@cf/meta/m2m100-1.2b';

async function sha(s: string) {
  const d = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function aiTranslate(acc: string, token: string, text: string, from: string, to: string): Promise<string> {
  const res = await fetch(`https://api.cloudflare.com/client/v4/accounts/${acc}/ai/run/${MODEL}`, {
    method: 'POST', headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({ text, source_lang: from, target_lang: to }),
  });
  if (!res.ok) throw new Error(`cf_${res.status}`);
  const j: any = await res.json();
  const out = j?.result?.translated_text;
  if (typeof out !== 'string' || !out.trim()) throw new Error('cf_empty');
  return out;
}

async function translateText(acc: string, token: string, text: string, from: string, to: string): Promise<string> {
  const { parts, layout } = chunkText(text.slice(0, MAX_CHARS));
  const done: string[] = new Array(parts.length);
  for (let i = 0; i < parts.length; i += 4) {                                 // 4개씩 동시에
    await Promise.all(parts.slice(i, i + 4).map(async (p, k) => {
      const pieces = p.split('\u0001');
      const outs: string[] = [];
      for (const piece of pieces) outs.push(await aiTranslate(acc, token, piece, from, to));
      done[i + k] = outs.join(' ');
    }));
  }
  return layout.map((p) => (p === null ? '' : done[p])).join('\n');
}

async function translateHandler(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return json({ status: 'method_not_allowed' }, 405);
  try {
    const url = Deno.env.get('SUPABASE_URL'), serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!url || !serviceKey) return json({ status: 'server_not_ready' }, 500);
    const token = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
    if (!token) return json({ status: 'unauthorized' }, 401);
    const db = createClient(url, serviceKey, { auth: { persistSession: false } });
    const { data: who, error: whoErr } = await db.auth.getUser(token);
    if (whoErr || !who?.user || who.user.is_anonymous) return json({ status: 'unauthorized' }, 401);

    let body: any = {};
    try { body = (await req.json()) ?? {}; } catch { /* 본문 없음 */ }
    const kind = String(body.kind ?? ''), id = String(body.id ?? ''), lang = String(body.lang ?? '');
    if (!['post', 'comment', 'meetup'].includes(kind) || !/^[0-9a-f-]{36}$/i.test(id) || !APP_LANGS.includes(lang)) return json({ status: 'bad_request' }, 400);

    const acc = Deno.env.get('CF_ACCOUNT_ID'), cf = Deno.env.get('CF_AI_TOKEN');
    if (!acc || !cf) return json({ status: 'not_configured' });

    // 원문은 DB 에서 직접 읽는다 (숨김 글은 제외)
    let title: string | null = null, text = '', authorId = '';
    if (kind === 'post') {
      const { data } = await db.from('posts').select('title, body, author_id, is_hidden').eq('id', id).maybeSingle();
      if (!data || data.is_hidden) return json({ status: 'not_found' }, 404);
      title = data.title; text = data.body; authorId = data.author_id;
    } else if (kind === 'comment') {
      const { data } = await db.from('comments').select('body, author_id, is_hidden').eq('id', id).maybeSingle();
      if (!data || data.is_hidden) return json({ status: 'not_found' }, 404);
      text = data.body; authorId = data.author_id;
    } else {
      const { data } = await db.from('meetups').select('title, description, host_id, is_hidden').eq('id', id).maybeSingle();
      if (!data || data.is_hidden) return json({ status: 'not_found' }, 404);
      title = data.title; text = data.description; authorId = data.host_id;
    }

    const { data: prof } = await db.from('profiles').select('language').eq('id', authorId).maybeSingle();
    const from = detectLang(`${title ?? ''}\n${text}`, String(prof?.language ?? ''));
    if (from === lang || (from === 'zh' && lang === 'zh-TW') || (from === 'zh-TW' && lang === 'zh')) return json({ status: 'same', from });

    const hash = await sha(`${title ?? ''}\u0000${text}`);
    const { data: hit } = await db.from('translations').select('src_hash, title, body').eq('kind', kind).eq('ref_id', id).eq('lang', lang).maybeSingle();
    if (hit && hit.src_hash === hash) return json({ status: 'ok', from, title: hit.title, body: hit.body, cached: true });

    const { data: allowed } = await db.rpc('translate_use', { p_user: who.user.id, p_limit: DAILY_LIMIT });
    if (allowed === false) return json({ status: 'limit' });

    try {
      const outTitle = title ? await translateText(acc, cf, title, M2M[from], M2M[lang]) : null;
      const outBody = await translateText(acc, cf, text, M2M[from], M2M[lang]);
      await db.from('translations').upsert({ kind, ref_id: id, lang, src_hash: hash, title: outTitle, body: outBody.slice(0, 12000) });
      return json({ status: 'ok', from, title: outTitle, body: outBody });
    } catch (e) {
      return json({ status: 'failed', message: String((e as Error).message ?? e).slice(0, 80) });
    }
  } catch (e) {
    return json({ status: 'error', message: String((e as Error).message ?? e).slice(0, 120) }, 500);
  }
}

// ================= 지도 좌표 변환 =================
const GEO_LIMIT = 30;
const SITE = 'https://korealink.stppbabe.workers.dev';
const UA = `KoreaLink/1.0 (${Deno.env.get('GEOCODE_CONTACT') || SITE})`;
const NOT_FOUND_RETRY_DAYS = 3;

export const normKey = (s: string) => s.trim().toLowerCase().replace(/\s+/g, ' ');
export const inKorea = (lat: number, lng: number) => lat >= 32 && lat <= 39.5 && lng >= 123 && lng <= 132.5;

async function nominatim(q: string): Promise<{ lat: number; lng: number } | null> {
  const url = `https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&countrycodes=kr&accept-language=ko&q=${encodeURIComponent(q)}`;
  const r = await fetch(url, { headers: { 'user-agent': UA, accept: 'application/json' } });
  if (!r.ok) throw new Error(`nominatim_${r.status}`);
  const a = await r.json();
  const lat = Number(a?.[0]?.lat), lng = Number(a?.[0]?.lon);
  return Number.isFinite(lat) && Number.isFinite(lng) && inKorea(lat, lng) ? { lat, lng } : null;
}

async function geocodeHandler(req: Request): Promise<Response> {
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const authHeader = req.headers.get('Authorization') ?? '';
    const asUser = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: authHeader } } });
    const { data: u } = await asUser.auth.getUser();
    const uid = u?.user?.id;
    if (!uid || (u.user as any).is_anonymous) return json({ status: 'unauthorized' }, 401);

    const body = await req.json().catch(() => ({}));
    const postId = String(body?.post_id ?? '');
    if (!/^[0-9a-f-]{36}$/.test(postId)) return json({ status: 'bad_request' }, 400);

    const db = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    const { data: post } = await db.from('posts').select('id,author_id,place_name,lat,lng,is_hidden').eq('id', postId).maybeSingle();
    if (!post || post.author_id !== uid || post.is_hidden) return json({ status: 'forbidden' }, 403);
    const text = String(post.place_name ?? '').trim();
    if (!text) return json({ status: 'no_place' });
    if (post.lat != null && post.lng != null) return json({ status: 'already' });

    const key = normKey(text).slice(0, 150);
    let hit: { lat: number; lng: number } | null = null;
    const { data: c } = await db.from('geocode_cache').select('lat,lng,found,created_at').eq('key', key).maybeSingle();
    const fresh = c && (c.found || Date.now() - new Date(c.created_at).getTime() < NOT_FOUND_RETRY_DAYS * 86400000);
    if (fresh) {
      hit = c.found ? { lat: c.lat, lng: c.lng } : null;
    } else {
      const { data: ok } = await db.rpc('geocode_use', { p_user: uid, p_limit: GEO_LIMIT });
      if (!ok) return json({ status: 'limit' });
      try {
        hit = await nominatim(text);
        // 괄호 안 설명을 빼고 한 번 더 시도 (예: "감천문화마을 (부산)")
        if (!hit) { const s = text.replace(/\(.*?\)|\[.*?\]/g, ' ').replace(/\s+/g, ' ').trim(); if (s && s !== text) hit = await nominatim(s); }
      } catch { return json({ status: 'failed' }); }
      await db.from('geocode_cache').upsert({ key, lat: hit?.lat ?? null, lng: hit?.lng ?? null, found: !!hit, created_at: new Date().toISOString() });
    }
    if (!hit) return json({ status: 'not_found' });
    const { error } = await db.from('posts').update({ lat: hit.lat, lng: hit.lng }).eq('id', postId).is('lat', null);
    if (error) return json({ status: 'failed' });
    return json({ status: 'ok' });
  } catch {
    return json({ status: 'error' }, 500);
  }
}

// ---- 요청 나누기 ----
Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  let b: any = null;
  try { b = await req.clone().json(); } catch { /* 본문 없음 */ }
  return b && typeof b.post_id === 'string' ? geocodeHandler(req) : translateHandler(req);
});
