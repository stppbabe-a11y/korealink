-- =====================================================================
-- 036_admin_member_email.sql | 관리자 회원 목록에 가입 이메일 표시 + 이메일로 검색
--   * 관리자만 호출 가능(is_admin 아니면 forbidden). 일반 회원/비로그인은 호출 불가. 이메일은 auth.users 에서 읽기만 하며 어디에도 복사·저장하지 않습니다.
--   * 031~035 가 먼저 적용돼 있어야 합니다. 여러 번 실행해도 안전합니다(함수만 다시 만듦, 데이터 변경 없음).
--   * 되돌리기: 034 의 admin_list_users 부분을 다시 실행.
-- =====================================================================
drop function if exists public.admin_list_users(text, integer, integer, text);
create function public.admin_list_users(p_query text default '', p_limit integer default 30, p_offset integer default 0, p_sort text default 'recent')
returns table (
  id uuid, username text, display_name text, role text, is_banned boolean, created_at timestamptz, country text,
  last_seen_at timestamptz, post_count integer, comment_count integer, chat_count integer, meetup_count integer, like_count integer, last_post_at timestamptz, points integer, email text
)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_like text := '%' || replace(replace(replace(coalesce(p_query, ''), '\', '\\'), '%', '\%'), '_', '\_') || '%';
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
    with s as (
    select p.id, p.username, p.display_name, p.role, p.is_banned, p.created_at, p.country,
           greatest(ua.last_seen_at, au.last_sign_in_at, public._member_last_activity(p.id)) as last_seen_at,
           (select count(*)::int from public.posts x where x.author_id = p.id) as post_count,
           (select count(*)::int from public.comments x where x.author_id = p.id) as comment_count,
           (select count(*)::int from public.chat_messages x where x.author_id = p.id)
             + (select count(*)::int from public.meetup_messages x where x.author_id = p.id) as chat_count,
           (select count(*)::int from public.meetups x where x.host_id = p.id)
             + (select count(*)::int from public.meetup_members x where x.user_id = p.id and x.status = 'joined') as meetup_count,
           (select count(*)::int from public.post_likes x where x.user_id = p.id)
             + (select count(*)::int from public.comment_likes x where x.user_id = p.id) as like_count,
           (select max(x.created_at) from public.posts x where x.author_id = p.id) as last_post_at,
           coalesce((select up.points from public.user_points up where up.user_id = p.id), 0) as points,
           au.email::text as email
    from public.profiles p
    left join public.user_activity ua on ua.user_id = p.id
    left join auth.users au on au.id = p.id
    where p.username ilike v_like or coalesce(p.display_name, '') ilike v_like or coalesce(au.email, '') ilike v_like
    )
    select s.* from s
    order by case when p_sort = 'new' then s.created_at end desc nulls last,
             case when p_sort = 'old' then s.created_at end asc nulls last,
             case when p_sort = 'last_post' then s.last_post_at end desc nulls last,
             case when p_sort = 'posts' then s.post_count end desc nulls last,
             case when p_sort = 'likes' then s.like_count end desc nulls last,
             case when p_sort = 'points' then s.points end desc nulls last,
             case when p_sort not in ('new','old','last_post','posts','likes','points') then s.last_seen_at end desc nulls last,
             s.created_at desc
    limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

revoke all on function public.admin_user_stats(), public.admin_list_users(text, integer, integer, text) from public, anon, authenticated;
grant execute on function public.admin_user_stats(), public.admin_list_users(text, integer, integer, text) to authenticated;
