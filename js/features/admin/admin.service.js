// admin.service.js | 관리자 기능 서버 통신
// ★ 이 파일의 모든 호출은 서버가 "요청한 사람이 진짜 관리자인지" 다시 확인합니다.
//   (화면에서 관리자 메뉴를 숨기는 것은 편의일 뿐이고, 보안은 서버의 is_admin() 이 담당)
import { sb } from '../../core/supabase.js';

export async function listReports(status = 'open') {
  const { data, error } = await sb.rpc('admin_list_reports', { p_status: status });
  if (error) throw error;
  return data;
}

export async function resolveReport(id, status) {
  const { error } = await sb.rpc('admin_resolve_report', { p_id: id, p_status: status });
  if (error) throw error;
}

export async function setHidden(type, id, hidden) {
  const { error } = await sb.rpc('admin_set_hidden', { p_type: type, p_id: id, p_hidden: hidden });
  if (error) throw error;
}

export async function deleteMessage(id) {
  const { error } = await sb.from('chat_messages').delete().eq('id', id);
  if (error) throw error;
}

export async function setBan(userId, banned) {
  const { error } = await sb.rpc('admin_set_ban', { p_user: userId, p_banned: banned });
  if (error) throw error;
}

export async function listUsers(query = '', { offset = 0, sort = 'recent', limit = 30 } = {}) {
  const { data, error } = await sb.rpc('admin_list_users', { p_query: query, p_limit: limit, p_offset: offset, p_sort: sort });
  if (error) throw error;
  return data;
}

// 총 회원수 · 24시간/7일 활동 · 7일 신규 · 차단 (한 줄짜리 결과)
export async function userStats() {
  const { data, error } = await sb.rpc('admin_user_stats');
  if (error) throw error;
  return Array.isArray(data) ? data[0] : data;
}

// 가입 경로별 인원 (SQL 038)
export async function signupSources() {
  const { data, error } = await sb.rpc('admin_signup_sources');
  if (error) throw error;
  return data;
}

export async function listAllRooms() {
  const { data, error } = await sb.from('chat_rooms').select('id,slug,name,description,is_active').order('created_at');
  if (error) throw error;
  return data;
}

export async function createRoom({ slug, name, description }) {
  const { error } = await sb.from('chat_rooms').insert({ slug, name, description: description || null });
  if (error) throw error;
}

export async function setRoomActive(id, isActive) {
  const { error } = await sb.from('chat_rooms').update({ is_active: isActive }).eq('id', id);
  if (error) throw error;
}

// 모든 글의 모든 댓글(숨김 포함, 최신순). 관리자만 호출 가능.
export async function listComments(query = '', { offset = 0, limit = 30 } = {}) {
  const { data, error } = await sb.rpc('admin_list_comments', { p_query: query, p_limit: limit, p_offset: offset });
  if (error) throw error;
  return data;
}

export async function deleteComment(id) {
  const { error } = await sb.from('comments').delete().eq('id', id);
  if (error) throw error;
}
