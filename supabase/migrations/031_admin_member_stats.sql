-- =====================================================================
-- 031_admin_member_stats.sql | 관리자 "회원" 탭: 총 회원수 · 최종 방문 시각 · 활동 요약
--   * 최종 방문: 회원이 앱을 열 때 touch_last_seen() 이 서버에 기록(5분에 한 번만 갱신). 기록 표 user_activity 는 정책 없음 = 서버 전용.
--     (옛 회원은 기록이 생기기 전까지 마지막 로그인 시각(auth.users.last_sign_in_at)으로 대신 표시)
--   * admin_user_stats() = 총 회원수/24시간·7일 활동/7일 신규/차단. admin_list_users() = 회원별 방문·활동 수. 둘 다 관리자만(서버 is_admin() 확인).
--   * 되돌리기: drop function public.touch_last_seen(), public.admin_user_stats(), public.admin_list_users(text,integer,integer,text);
--               drop table public.user_activity;  (그 뒤 003 의 admin_list_users(text,integer) 정의를 다시 실행)
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
create table if not exists public.user_activity (
  user_id      uuid primary key references public.profiles (id) on delete cascade,
  last_seen_at timestamptz not null default now()
);
alter table public.user_activity enable row level security;
revoke all on public.user_activity from anon, authenticated;

-- 내 최종 방문 시각 갱신 (게스트(익명)는 기록 안 함, 5분 안에는 다시 쓰지 않음)
create or replace function public.touch_last_seen()
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := (select auth.uid());
begin
  if me is null or coalesce((select (auth.jwt() ->> 'is_anonymous')::boolean), false) then return; end if;
  insert into public.user_activity (user_id, last_seen_at)
    select me, now() where exists (select 1 from public.profiles where id = me)
  on conflict (user_id) do update set last_seen_at = now()
    where public.user_activity.last_seen_at < now() - interval '5 minutes';
end;
$$;

-- 상단 숫자 요약 (관리자 전용)
create or replace function public.admin_user_stats()
returns table (total integer, banned integer, new_7d integer, active_24h integer, active_7d integer)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
    with s as (
      select p.id, p.is_banned, p.created_at, greatest(ua.last_seen_at, au.last_sign_in_at) as seen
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

-- 회원 목록(방문·활동 포함). p_sort: 'recent'(최근 방문순, 기본) / 'new'(가입순)
drop function if exists public.admin_list_users(text, integer);
drop function if exists public.admin_list_users(text, integer, integer, text);
create function public.admin_list_users(p_query text default '', p_limit integer default 30, p_offset integer default 0, p_sort text default 'recent')
returns table (
  id uuid, username text, display_name text, role text, is_banned boolean, created_at timestamptz, country text,
  last_seen_at timestamptz, post_count integer, comment_count integer, chat_count integer, meetup_count integer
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
             + (select count(*)::int from public.meetup_members x where x.user_id = p.id and x.status = 'joined')
    from public.profiles p
    left join public.user_activity ua on ua.user_id = p.id
    left join auth.users au on au.id = p.id
    where p.username ilike v_like or coalesce(p.display_name, '') ilike v_like
    order by case when p_sort = 'new' then p.created_at end desc nulls last,
             greatest(ua.last_seen_at, au.last_sign_in_at) desc nulls last, p.created_at desc
    limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

revoke all on function public.touch_last_seen(), public.admin_user_stats(), public.admin_list_users(text, integer, integer, text) from public, anon, authenticated;
grant execute on function public.touch_last_seen(), public.admin_user_stats(), public.admin_list_users(text, integer, integer, text) to authenticated;
