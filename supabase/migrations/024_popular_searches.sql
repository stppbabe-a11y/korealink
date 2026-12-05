-- =====================================================================
-- 024_popular_searches.sql | "인기 검색어" (둘러보기 화면)
--   * 로그인한 회원이 커뮤니티에서 검색한 단어를 저장합니다. 표는 서버 함수로만 읽고 쓸 수 있습니다(직접 접근 불가).
--   * 인기 검색어는 "서로 다른 회원 2명 이상"이 같은 단어를 검색했을 때만, 단어와 인원수만 공개됩니다. (한 사람의 검색은 노출되지 않음)
--   * 같은 회원의 같은 단어는 하루 1번만 기록, 1시간에 30개까지, 내 기록은 30일이 지나면 자동 삭제, 회원 탈퇴 시 함께 삭제됩니다.
--   * 게스트·정지된 계정은 기록되지 않습니다(조용히 무시). 여러 번 실행해도 안전합니다.
-- =====================================================================
create table if not exists public.search_log (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  term text not null check (char_length(term) between 2 and 30),
  created_at timestamptz not null default now()
);
create index if not exists search_log_term_idx on public.search_log (term, created_at desc);
create index if not exists search_log_user_idx on public.search_log (user_id, created_at desc);

alter table public.search_log enable row level security;
revoke all on public.search_log from anon, authenticated;          -- 정책 없음 = 서버 함수만 접근

-- 검색어 기록 (앞뒤 공백 제거, 소문자, 연속 공백 1칸). 조건에 안 맞으면 오류 없이 무시합니다.
create or replace function public.log_search(p_term text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := (select auth.uid()); tm text;
begin
  if me is null or coalesce((select (auth.jwt() ->> 'is_anonymous')::boolean), false) then return; end if;
  if not public.can_write() then return; end if;
  tm := lower(regexp_replace(btrim(coalesce(p_term, '')), '\s+', ' ', 'g'));
  if char_length(tm) < 2 or char_length(tm) > 30 then return; end if;
  delete from public.search_log where user_id = me and created_at < now() - interval '30 days';
  if (select count(*) from public.search_log where user_id = me and created_at > now() - interval '1 hour') >= 30 then return; end if;
  if exists (select 1 from public.search_log where user_id = me and term = tm and created_at > now() - interval '1 day') then return; end if;
  insert into public.search_log (user_id, term) values (me, tm);
end;
$$;

-- 인기 검색어: 최근 p_days일(1~30) 동안 서로 다른 회원 2명 이상이 검색한 단어를 많이 검색된 순으로 (최대 20개)
create or replace function public.popular_searches(p_days int default 7, p_limit int default 10)
returns table (term text, searchers int)
language sql stable security definer set search_path = ''
as $$
  select s.term, count(distinct s.user_id)::int as searchers
  from public.search_log s
  where s.created_at > now() - make_interval(days => least(greatest(coalesce(p_days, 7), 1), 30))
  group by s.term
  having count(distinct s.user_id) >= 2
  order by searchers desc, max(s.created_at) desc
  limit least(greatest(coalesce(p_limit, 10), 1), 20);
$$;

revoke all on function public.log_search(text), public.popular_searches(int, int) from public, anon, authenticated;
grant execute on function public.log_search(text) to authenticated;
grant execute on function public.popular_searches(int, int) to anon, authenticated;
