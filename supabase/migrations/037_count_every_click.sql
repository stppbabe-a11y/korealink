-- =====================================================================
-- 037_count_every_click.sql | 조회수: 글을 열 때마다 무조건 +1
--   * 글쓴이 본인, 이미 본 글, 연달아 다시 열기, 비회원 모두 셉니다(시간 제한 없음).
--   * 028 을 실행하지 않은 DB 에서도 이 파일 하나로 적용됩니다.
--   * 되돌리기: 028 파일을 다시 실행하면 "20초 안 연속은 1번" 규칙으로 돌아갑니다.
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

drop function if exists public.record_post_view(uuid, text);
create function public.record_post_view(p_post uuid, p_anon text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := (select auth.uid()); who text;
begin
  if me is not null and not coalesce((select (auth.jwt() ->> 'is_anonymous')::boolean), false) then
    who := 'u' || me::text;
  elsif p_anon is not null and p_anon ~ '^[0-9a-f]{16,32}$' then
    who := 'a' || p_anon;
  else
    who := 'a0000000000000000';   -- 식별값이 없는 비회원
  end if;
  update public.posts set view_count = view_count + 1 where id = p_post;
  if not found then return; end if;
  insert into public.post_views (post_id, viewer) values (p_post, who);
  if random() < 0.02 then delete from public.post_views where created_at < now() - interval '30 days'; end if;
  begin
    perform public._check_top5(p_post);
  exception when others then null;       -- 알림 계산이 실패해도 조회수는 반드시 올라가야 함
  end;
end;
$$;
revoke all on function public.record_post_view(uuid, text) from public, anon, authenticated;
grant execute on function public.record_post_view(uuid, text) to anon, authenticated;

-- 확인: 결과가 true 면 적용 완료
select position('20 seconds' in prosrc) = 0 and position('a0000000000000000' in prosrc) > 0 as "037 적용됨"
  from pg_proc where oid = 'public.record_post_view(uuid, text)'::regprocedure;
