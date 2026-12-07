-- =====================================================================
-- 026_post_views.sql | 글 조회수 + "실시간 조회수 TOP5 여행지"
--   * 글을 열면 앱이 record_post_view 를 부릅니다. 서버가 "같은 사람(또는 같은 기기) · 같은 글 · 같은 날" 1번만 세고,
--     내 글을 내가 본 것·숨겨진 글은 세지 않습니다. 조회수 숫자(view_count)는 서버 함수만 바꿀 수 있습니다(직접 수정 불가).
--   * 조회 기록 표(post_views)는 정책 없음 = 서버 전용. 30일 지난 기록은 자동 정리됩니다.
--   * TOP5 = 최근 7일 동안 그 장소가 적힌 글들의 조회 수 합계 순. 장소 이름·조회수만 공개됩니다.
--   * TOP5 알림(025)은 이제 "조회수 TOP5" 기준으로, 조회가 생길 때 확인합니다.
--   * 되돌리기: drop trigger 없음. drop function public.record_post_view(uuid, text), public.top_places_by_views(int, int);
--               drop table public.post_views;  alter table public.posts drop column view_count;
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
alter table public.posts add column if not exists view_count integer not null default 0;

create table if not exists public.post_views (
  post_id uuid not null references public.posts (id) on delete cascade,
  viewer  text not null check (viewer ~ '^[ua][0-9a-f-]{16,40}$'),
  day     date not null default current_date,
  created_at timestamptz not null default now(),
  primary key (post_id, viewer, day)
);
create index if not exists post_views_time_idx on public.post_views (created_at desc);
alter table public.post_views enable row level security;
revoke all on public.post_views from anon, authenticated;

-- 조회 1건 기록 (로그인 회원은 계정 기준, 비회원은 기기 번호 기준)
create or replace function public.record_post_view(p_post uuid, p_anon text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := (select auth.uid()); who text; a uuid; n int;
begin
  if me is not null and not coalesce((select (auth.jwt() ->> 'is_anonymous')::boolean), false) then
    who := 'u' || me::text;
  elsif p_anon is not null and p_anon ~ '^[0-9a-f]{16,32}$' then
    who := 'a' || p_anon;
  else return; end if;
  select author_id into a from public.posts where id = p_post and not is_hidden;
  if not found or a = me then return; end if;
  insert into public.post_views (post_id, viewer) values (p_post, who) on conflict do nothing;
  get diagnostics n = row_count;
  if n = 0 then return; end if;
  update public.posts set view_count = view_count + 1 where id = p_post;
  if random() < 0.02 then delete from public.post_views where created_at < now() - interval '30 days'; end if;
  perform public._check_top5(p_post);
end;
$$;

-- 실시간 조회수 TOP: 최근 p_days일(1~30) 조회 수 합계가 큰 장소 (최대 20개)
create or replace function public.top_places_by_views(p_days int default 7, p_limit int default 5)
returns table (name text, region text, posts int, views int, cover text)
language sql stable security definer set search_path = ''
as $$
  with v as (
    select public.place_key(p.place_name) as k, p.id as pid, count(*)::int as c
    from public.post_views pv join public.posts p on p.id = pv.post_id
    where pv.created_at > now() - make_interval(days => least(greatest(coalesce(p_days, 7), 1), 30))
      and p.place_name is not null and not p.is_hidden
    group by 1, 2
  ), g as (
    select k, sum(c)::int as views, count(*)::int as posts from v group by k
  )
  select (select left(btrim(p.place_name), 100) from public.posts p where public.place_key(p.place_name) = g.k and not p.is_hidden order by p.created_at desc limit 1),
         (select p.region from public.posts p where public.place_key(p.place_name) = g.k and not p.is_hidden order by p.created_at desc limit 1),
         g.posts, g.views,
         (select p.images[1] from public.posts p where public.place_key(p.place_name) = g.k and not p.is_hidden and cardinality(p.images) > 0 order by p.created_at desc limit 1)
  from g order by g.views desc, g.posts desc
  limit least(greatest(coalesce(p_limit, 5), 1), 20);
$$;

-- TOP5 알림 확인을 "조회수 TOP5" 기준으로 교체 (좋아요/댓글/새 글 때는 더 이상 확인하지 않음 = 서버 부담 감소)
create or replace function public._check_top5(p_post uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare k text; pn text; r record;
begin
  select public.place_key(place_name), left(btrim(place_name), 100) into k, pn from public.posts where id = p_post and place_name is not null and not is_hidden;
  if k is null or k = '' then return; end if;
  if not exists (
    select 1 from (
      select public.place_key(p.place_name) as pk
      from public.post_views pv join public.posts p on p.id = pv.post_id
      where pv.created_at > now() - interval '7 days' and p.place_name is not null and not p.is_hidden
      group by 1 order by count(*) desc, count(distinct p.id) desc limit 5
    ) t where t.pk = k
  ) then return; end if;
  for r in
    select distinct on (author_id) id, author_id from public.posts
    where not is_hidden and created_at > now() - interval '7 days' and public.place_key(place_name) = k
    order by author_id, created_at desc
  loop
    if exists (select 1 from public.notifications where user_id = r.author_id and kind = 'post_top5' and title = pn
               and created_at > now() - interval '7 days') then continue; end if;
    insert into public.notifications (user_id, kind, post_id, title) values (r.author_id, 'post_top5', r.id, pn);
  end loop;
end;
$$;
create or replace function public.notify_like_trg() returns trigger
language plpgsql security definer set search_path = ''
as $$ begin perform public._notify_post(new.post_id, new.user_id, 'post_like'); return new; end; $$;
create or replace function public.notify_comment_trg() returns trigger
language plpgsql security definer set search_path = ''
as $$ begin perform public._notify_post(new.post_id, new.author_id, 'post_comment'); return new; end; $$;
drop trigger if exists notify_post_top5_trg on public.posts;
drop function if exists public.notify_post_top5_trg();

revoke all on function public._check_top5(uuid), public.notify_like_trg(), public.notify_comment_trg(),
  public.record_post_view(uuid, text), public.top_places_by_views(int, int) from public, anon, authenticated;
grant execute on function public.record_post_view(uuid, text) to anon, authenticated;
grant execute on function public.top_places_by_views(int, int) to anon, authenticated;
