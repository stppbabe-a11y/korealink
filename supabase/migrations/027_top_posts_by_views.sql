-- =====================================================================
-- 027_top_posts_by_views.sql | "실시간 조회수 TOP5"를 장소 이름이 아니라 "글 제목" 기준으로 바꿉니다.
--   * 최근 p_days일(1~30) 동안 조회수가 많은 글 순 (숨김 글 제외). 글 번호·제목·지역·조회수·대표 사진만 공개됩니다.
--   * TOP5 알림(025/026)도 같은 기준: 내 글이 조회수 TOP5에 들면 글쓴이에게 알림(같은 글은 7일에 1번).
--   * 되돌리기: drop function public.top_posts_by_views(int, int); (알림은 026 파일을 다시 실행하면 원래대로)
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
create or replace function public.top_posts_by_views(p_days int default 7, p_limit int default 5)
returns table (id uuid, title text, region text, views int, cover text)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.title, p.region, count(*)::int as views,
         case when cardinality(p.images) > 0 then p.images[1] end as cover
  from public.post_views pv join public.posts p on p.id = pv.post_id
  where pv.created_at > now() - make_interval(days => least(greatest(coalesce(p_days, 7), 1), 30))
    and not p.is_hidden
  group by p.id
  order by views desc, p.created_at desc
  limit least(greatest(coalesce(p_limit, 5), 1), 20);
$$;
revoke all on function public.top_posts_by_views(int, int) from public, anon, authenticated;
grant execute on function public.top_posts_by_views(int, int) to anon, authenticated;

create or replace function public._check_top5(p_post uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare a uuid; ttl text;
begin
  select author_id, left(title, 120) into a, ttl from public.posts where id = p_post and not is_hidden;
  if a is null then return; end if;
  if not exists (
    select 1 from (
      select pv.post_id from public.post_views pv join public.posts p on p.id = pv.post_id
      where pv.created_at > now() - interval '7 days' and not p.is_hidden
      group by pv.post_id order by count(*) desc, max(p.created_at) desc limit 5
    ) t where t.post_id = p_post
  ) then return; end if;
  if exists (select 1 from public.notifications where user_id = a and kind = 'post_top5' and post_id = p_post
             and created_at > now() - interval '7 days') then return; end if;
  insert into public.notifications (user_id, kind, post_id, title) values (a, 'post_top5', p_post, ttl);
end;
$$;
revoke all on function public._check_top5(uuid) from public, anon, authenticated;
