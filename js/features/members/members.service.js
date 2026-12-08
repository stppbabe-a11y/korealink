// members.service.js | 회원 목록 (글로벌 프렌즈). 공개된 칸만 읽습니다: 사진·이름·국가·가입일 (비공개로 한 칸은 서버가 이미 비워 둠)
import { sb } from '../../core/supabase.js';

export const PAGE = 30;
const COLS = 'id,username,display_name,avatar_path,country,created_at';

// country: '' = 전체, 'KR' 같은 국가 코드 = 그 나라만
export async function listMembers({ country = '', page = 0 } = {}) {
  let q = sb.from('profiles').select(COLS, { count: 'exact' }).order('created_at', { ascending: false }).range(page * PAGE, page * PAGE + PAGE - 1);
  if (/^[A-Z]{2}$/.test(country)) q = q.eq('country', country);
  const { data, error, count } = await q;
  if (error) throw error;
  return { items: data ?? [], total: count ?? 0, hasMore: (data?.length ?? 0) === PAGE };
}
