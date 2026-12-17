-- =====================================================================
-- 032_admin_member_likes.sql | 관리자 "회원" 탭에 "회원이 누른 좋아요 수"(글 좋아요 + 댓글 좋아요) 추가
--   * admin_list_users 에 like_count 열만 늘립니다 (031 이 먼저 적용돼 있어야 합니다). 관리자만 호출 가능(서버 is_admin() 확인).
--   * 되돌리기: 031_admin_member_stats.sql 의 admin_list_users 부분을 다시 실행.
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
-- 회원 목록(방문·활동·보낸 좋아요 수 포함). p_sort: 'recent'(최근 방문순, 기본) / 'new'(가입순)
drop function if exists public.admin_list_users(text, integer, integer, text);
create function public.admin_list_users(p_query text default '', p_limit integer default 30, p_offset integer default 0, p_sort text default 'recent')
returns table (
  id uuid, username text, display_name text, role text, is_banned boolean, created_at timestamptz, country text,
  last_seen_at timestamptz, post_count integer, comment_count integer, chat_count integer, meetup_count integer, like_count integer
)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_like text := '%' || replace(replace(replace(coalesce(p_query, ''), '\', '\\'), '%', '\%'), '_', '\_') || '%';
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
    select p.id, p.username, p.display_name, p.role, p.is_banned, p.created_at, p.country,
           greatest(ua.last_seen_at, au.last_sign_in_at),
           (select count(*)::int from public.posts x where x.author_id = p.id),
           (select count(*)::int from public.comments x where x.author_id = p.id),
           (select count(*)::int from public.chat_messages x where x.author_id = p.id)
             + (select count(*)::int from public.meetup_messages x where x.author_id = p.id),
           (select count(*)::int from public.meetups x where x.host_id = p.id)
             + (select count(*)::int from public.meetup_members x where x.user_id = p.id and x.status = 'joined'),
           (select count(*)::int from public.post_likes x where x.user_id = p.id)
             + (select count(*)::int from public.comment_likes x where x.user_id = p.id)
    from public.profiles p
    left join public.user_activity ua on ua.user_id = p.id
    left join auth.users au on au.id = p.id
    where p.username ilike v_like or coalesce(p.display_name, '') ilike v_like
    order by case when p_sort = 'new' then p.created_at end desc nulls last,
             greatest(ua.last_seen_at, au.last_sign_in_at) desc nulls last, p.created_at desc
    limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

revoke all on function public.admin_list_users(text, integer, integer, text) from public, anon, authenticated;
grant execute on function public.admin_list_users(text, integer, integer, text) to authenticated;
