-- =====================================================================
-- 034_admin_last_seen_fix.sql | 관리자 "최종 방문"이 실제보다 옛날로 나오는 문제 수정
--   원인: (1) 방문 기록(031)은 적용 이후 방문부터만 쌓임, (2) 앱을 계속 켜 둔 회원은 "마지막 로그인 시각"이 로그인한 날(예: 가입일)로 남음.
--   수정: 최종 방문 = 방문 기록 / 마지막 로그인 / 마지막 글·댓글·좋아요·채팅 중 가장 최근 시각. (글을 쓴 사람이 글보다 옛날 방문으로 나오지 않음)
--   * 031~033 이 먼저 적용돼 있어야 합니다. 내부 함수 _member_last_activity 는 앱에서 호출 불가(서버 함수 안에서만 사용).
--   * 되돌리기: 031 의 admin_user_stats, 033 의 admin_list_users 를 다시 실행. 여러 번 실행해도 안전합니다.
-- =====================================================================
create or replace function public._member_last_activity(p_user uuid)
returns timestamptz
language sql stable security definer set search_path = ''
as $$
  select greatest(
    (select max(x.created_at) from public.posts x where x.author_id = p_user),
    (select max(x.created_at) from public.comments x where x.author_id = p_user),
    (select max(x.created_at) from public.post_likes x where x.user_id = p_user),
    (select max(x.created_at) from public.comment_likes x where x.user_id = p_user),
    (select max(x.created_at) from public.chat_messages x where x.author_id = p_user),
    (select max(x.created_at) from public.meetup_messages x where x.author_id = p_user));
$$;
revoke all on function public._member_last_activity(uuid) from public, anon, authenticated;

-- 상단 숫자 요약 (관리자 전용)
create or replace function public.admin_user_stats()
returns table (total integer, banned integer, new_7d integer, active_24h integer, active_7d integer)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
    with s as (
      select p.id, p.is_banned, p.created_at, greatest(ua.last_seen_at, au.last_sign_in_at, public._member_last_activity(p.id)) as seen
      from public.profiles p
      left join public.user_activity ua on ua.user_id = p.id
      left join auth.users au on au.id = p.id)
    select count(*)::int,
           (count(*) filter (where s.is_banned))::int,
           (count(*) filter (where s.created_at > now() - interval '7 days'))::int,
           (count(*) filter (where s.seen > now() - interval '24 hours'))::int,
           (count(*) filter (where s.seen > now() - interval '7 days'))::int
    from s;
end;
$$;

drop function if exists public.admin_list_users(text, integer, integer, text);
create function public.admin_list_users(p_query text default '', p_limit integer default 30, p_offset integer default 0, p_sort text default 'recent')
returns table (
  id uuid, username text, display_name text, role text, is_banned boolean, created_at timestamptz, country text,
  last_seen_at timestamptz, post_count integer, comment_count integer, chat_count integer, meetup_count integer, like_count integer, last_post_at timestamptz, points integer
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
           coalesce((select up.points from public.user_points up where up.user_id = p.id), 0) as points
    from public.profiles p
    left join public.user_activity ua on ua.user_id = p.id
    left join auth.users au on au.id = p.id
    where p.username ilike v_like or coalesce(p.display_name, '') ilike v_like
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
