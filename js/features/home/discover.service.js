// discover.service.js | 둘러보기(홈)의 "실시간 TOP5 여행지 / 인기 여행지 / 내 주변 여행지&모임" 데이터
//   - 실제 글(posts)에 사람들이 적은 "장소 이름"을 모아 순위를 냅니다. 샘플/가짜 데이터 없음. 읽기 전용(공개 글만, 차단/숨김은 서버 규칙이 처리).
//   - 점수 = 글 수 x 3 + 좋아요 수 + 댓글 수 x 2. 같은 장소를 다르게 적은 것(대소문자/띄어쓰기)은 하나로 합침.
//   - 아래 숫자만 바꾸면 기준이 바뀝니다.
import { sb } from '../../core/supabase.js';
import { listMeetups } from '../meetups/meetups.service.js';

export const RECENT_DAYS = 7;     // "실시간" 기준 기간(일)
export const SAMPLE = 400;        // 최근 글 몇 개까지 보고 순위를 낼지
const COLS = 'place_name,region,images,like_count,comment_count,created_at';

const keyOf = (s) => String(s).trim().toLowerCase().replace(/\s+/g, ' ');

async function fetchPosts(region = '') {
  let q = sb.from('posts').select(COLS).eq('is_hidden', false).not('place_name', 'is', null)
    .order('created_at', { ascending: false }).limit(SAMPLE);
  if (region) q = q.eq('region', region);
  const { data, error } = await q;
  if (error) throw error;
  return data ?? [];
}

// 장소별로 모아서 점수 순으로 정렬
export function rankPlaces(posts, { sinceMs = 0, limit = 5 } = {}) {
  const map = new Map();
  for (const p of posts) {
    const name = String(p.place_name ?? '').trim();
    if (!name || new Date(p.created_at).getTime() < sinceMs) continue;
    const k = keyOf(name);
    const e = map.get(k) ?? { name, region: p.region, posts: 0, score: 0, cover: null };
    e.posts += 1;
    e.score += 3 + (p.like_count ?? 0) + (p.comment_count ?? 0) * 2;
    if (!e.cover && p.images?.[0]) e.cover = p.images[0];     // 가장 최근 글의 첫 사진
    map.set(k, e);
  }
  return [...map.values()].sort((a, b) => b.score - a.score || b.posts - a.posts).slice(0, limit);
}

// 인기 검색어: 서로 다른 회원 2명 이상이 검색한 단어만 서버(popular_searches)가 알려 줍니다. (SQL 024 를 아직 안 돌렸으면 빈 목록)
async function popularSearches() {
  try {
    const { data, error } = await sb.rpc('popular_searches', { p_days: 7, p_limit: 10 });
    return error ? [] : (data ?? []);
  } catch { return []; }
}

// 실시간 조회수 TOP5: 최근 7일 동안 그 장소가 적힌 글들의 조회 수 합계 (서버 함수 top_posts_by_views, SQL 027) — 장소 이름이 아니라 "글 제목"으로 보여 줍니다. 아직 적용 전이면 빈 목록.
async function topByViews() {
  try {
    const { data, error } = await sb.rpc('top_posts_by_views', { p_days: RECENT_DAYS, p_limit: 5 });
    if (!error) return data ?? [];
  } catch { /* 아래 대체 방법 사용 */ }
  // SQL 027 을 아직 안 돌렸을 때의 대체: 글에 저장된 전체 조회수 순 (조회가 있는 글만)
  try {
    const { data, error } = await sb.from('posts').select('id,title,region,images,view_count').eq('is_hidden', false)
      .gt('view_count', 0).order('view_count', { ascending: false }).limit(5);
    if (error) return [];
    return (data ?? []).map((p) => ({ id: p.id, title: p.title, region: p.region, views: p.view_count, cover: p.images?.[0] ?? null }));
  } catch { return []; }
}

export async function boardData() {
  const [live, searches] = await Promise.all([topByViews(), popularSearches()]);
  return { live, searches };
}

// 선택한 지역의 인기 장소 + 다가오는 모임
export async function nearData(region) {
  const [posts, meetups] = await Promise.all([
    fetchPosts(region).catch(() => []),
    listMeetups({ region, page: 0 }).then((r) => r.items.slice(0, 3)).catch(() => []),
  ]);
  return { places: rankPlaces(posts, { limit: 3 }), meetups };
}
