-- =====================================================================
-- 038_signup_sources.sql | 가입 경로(어떻게 알게 됐나) 수집
--   * 2026-12-30 0시(한국시간) 이후에 가입한 회원에게만 한 번 묻습니다. 게스트는 묻지 않습니다.
--   * 답은 서버 전용 표에 저장하고, 관리자는 "경로별 인원수"만 봅니다. 탈퇴하면 함께 삭제됩니다.
--   * 여러 번 실행해도 안전합니다. 되돌리기: 아래 함수 3개와 signup_sources 표를 drop.
-- =====================================================================
create table if not exists public.signup_sources (
  user_id    uuid primary key references public.profiles (id) on delete cascade,
  source     text not null check (source in ('youtube','search','friend','reddit','social','other','skip')),
  created_at timestamptz not null default now()
);
alter table public.signup_sources enable row level security;
revoke all on public.signup_sources from anon, authenticated;

drop function if exists public.should_ask_signup_source();
create function public.should_ask_signup_source()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select not public.is_guest()
     and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.created_at >= timestamptz '2026-12-30 00:00+09')
     and not exists (select 1 from public.signup_sources s where s.user_id = (select auth.uid()));
$$;

drop function if exists public.set_signup_source(text);
create function public.set_signup_source(p_source text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.should_ask_signup_source() then return; end if;
  insert into public.signup_sources (user_id, source) values ((select auth.uid()), p_source)
  on conflict (user_id) do nothing;
end;
$$;

drop function if exists public.admin_signup_sources();
create function public.admin_signup_sources()
returns table (source text, n integer)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query select s.source, count(*)::int from public.signup_sources s group by s.source order by 2 desc, 1;
end;
$$;

revoke all on function public.should_ask_signup_source(), public.set_signup_source(text), public.admin_signup_sources() from public, anon, authenticated;
grant execute on function public.should_ask_signup_source(), public.set_signup_source(text), public.admin_signup_sources() to authenticated;

-- 확인: 결과가 true 면 적용 완료
select to_regclass('public.signup_sources') is not null as "038 적용됨";
