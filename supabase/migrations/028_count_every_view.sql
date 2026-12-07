-- =====================================================================
-- 028_count_every_view.sql | 조회수: 누구든(내 글을 내가 열어도, 하루에 여러 번도) 글을 열 때마다 올라갑니다.
--   * 단, 같은 사람(기기)이 같은 글을 20초 안에 연달아 새로고침하는 것은 1번으로 셉니다(도배 방지).
--   * 조회수 기록이 실패해도 알림 계산(_check_top5) 오류 때문에 조회수가 안 오르는 일이 없도록 분리했습니다.
--   * 되돌리기: 026 파일을 다시 실행하면 "하루 1번" 규칙으로 돌아갑니다(표 구조는 그대로 두어도 안전).
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
do $$
begin
  if exists (select 1 from pg_constraint where conname = 'post_views_pkey' and conrelid = 'public.post_views'::regclass)
     and not exists (select 1 from pg_attribute where attrelid = 'public.post_views'::regclass and attname = 'id' and not attisdropped) then
    alter table public.post_views drop constraint post_views_pkey;
    alter table public.post_views add column id bigint generated always as identity;
    alter table public.post_views add primary key (id);
  end if;
end $$;
create index if not exists post_views_recent_idx on public.post_views (post_id, viewer, created_at desc);

create or replace function public.record_post_view(p_post uuid, p_anon text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := (select auth.uid()); who text;
begin
  if me is not null and not coalesce((select (auth.jwt() ->> 'is_anonymous')::boolean), false) then
    who := 'u' || me::text;
  elsif p_anon is not null and p_anon ~ '^[0-9a-f]{16,32}$' then
    who := 'a' || p_anon;
  else return; end if;
  if not exists (select 1 from public.posts where id = p_post and not is_hidden) then return; end if;
  if exists (select 1 from public.post_views where post_id = p_post and viewer = who and created_at > now() - interval '20 seconds') then return; end if;
  insert into public.post_views (post_id, viewer) values (p_post, who);
  update public.posts set view_count = view_count + 1 where id = p_post;
  if random() < 0.02 then delete from public.post_views where created_at < now() - interval '30 days'; end if;
  begin
    perform public._check_top5(p_post);
  exception when others then null;       -- 알림 계산이 실패해도 조회수는 반드시 올라가야 함
  end;
end;
$$;
revoke all on function public.record_post_view(uuid, text) from public, anon, authenticated;
grant execute on function public.record_post_view(uuid, text) to anon, authenticated;
