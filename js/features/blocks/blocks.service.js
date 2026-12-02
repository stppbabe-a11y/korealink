// blocks.service.js | 사용자 차단 / 해제 / 내가 차단한 회원 목록 (서버 함수 block_user, unblock_user, my_blocked_users 사용)
import { sb } from '../../core/supabase.js';

export async function blockUser(id) {
  const { error } = await sb.rpc('block_user', { p_user: id });
  if (error) throw error;
}

export async function unblockUser(id) {
  const { error } = await sb.rpc('unblock_user', { p_user: id });
  if (error) throw error;
}

export async function listBlocked() {
  const { data, error } = await sb.rpc('my_blocked_users');
  if (error) throw error;
  return data ?? [];
}

// 이 회원을 내가 차단했는지 (내 차단 표는 본인만 읽을 수 있음)
export async function isBlockedByMe(id) {
  const { data, error } = await sb.from('user_blocks').select('blocked_id').eq('blocked_id', id).maybeSingle();
  if (error) throw error;
  return !!data;
}
