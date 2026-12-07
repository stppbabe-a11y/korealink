-- =====================================================================
-- 029_geocode.sql | 글의 장소 글자 → 지도 좌표 변환용 서버 전용 표 (서버 함수 geocode 가 사용)
--   * geocode_cache : 같은 장소 글자는 한 번만 검색하고 결과를 저장 (무료 검색 서비스 부담 최소화). 정책 없음 = 앱에서 직접 접근 불가.
--   * geocode_usage : 회원당 하루 검색 횟수 제한(30회)용.
--   * 되돌리기: drop table public.geocode_cache, public.geocode_usage; drop function public.geocode_use(uuid, int);
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
create table if not exists public.geocode_cache (
  key text primary key check (char_length(key) <= 150),
  lat double precision, lng double precision,
  found boolean not null default false,
  created_at timestamptz not null default now(),
  check ((found and lat is not null and lng is not null) or not found)
);
create table if not exists public.geocode_usage (
  user_id uuid not null references public.profiles (id) on delete cascade,
  day date not null, n int not null default 0,
  primary key (user_id, day)
);
alter table public.geocode_cache enable row level security;
alter table public.geocode_usage enable row level security;
revoke all on public.geocode_cache, public.geocode_usage from anon, authenticated;     -- 정책 없음 = 서버 전용

create or replace function public.geocode_use(p_user uuid, p_limit int)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v int;
begin
  insert into public.geocode_usage (user_id, day, n) values (p_user, (now() at time zone 'utc')::date, 1)
  on conflict (user_id, day) do update set n = public.geocode_usage.n + 1 returning n into v;
  delete from public.geocode_usage where day < (now() at time zone 'utc')::date - 14;
  return v <= p_limit;
end $$;
revoke all on function public.geocode_use(uuid, int) from public, anon, authenticated;
grant execute on function public.geocode_use(uuid, int) to service_role;
