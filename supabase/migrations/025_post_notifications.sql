-- =====================================================================
-- 025_post_notifications.sql | 내 글 알림: 좋아요 / 댓글 / 실시간 TOP5 진입
--   * 알림은 서버 트리거만 만들 수 있습니다(앱·사용자는 직접 못 만듦 = 가짜 알림 방지). 내 알림만 읽기/읽음/삭제(015의 RLS 그대로).
--   * 내 행동(내 글에 내가 좋아요/댓글)은 알림 없음. 내가 차단한 사람의 행동도 알림 없음.
--   * 같은 글의 좋아요·댓글 알림은 알림 1개로 합쳐지고, 읽기 전에 쌓인 횟수(n)가 올라갑니다 (알림 폭탄 방지).
--   * TOP5: 장소 점수 = 글수x3 + 좋아요 + 댓글x2 (최근 7일, 앱의 "실시간 TOP5"와 같은 기준). 좋아요/댓글/새 글이 생겨 순위가 바뀔 때
--     TOP5 장소의 글 작성자에게 알림. 같은 사람·같은 장소는 7일에 한 번만.
--   * 되돌리기: drop trigger notify_like_trg on public.post_likes; drop trigger notify_comment_trg on public.comments;
--               drop trigger notify_post_top5_trg on public.posts;  (알림 표의 종류 제한만 남음. 안전)
--   * 여러 번 실행해도 안전합니다.
-- =====================================================================
alter table public.notifications add column if not exists post_id uuid references public.posts (id) on delete cascade;
alter table public.notifications add column if not exists n integer not null default 1;
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('meetup_approved', 'post_like', 'post_comment', 'post_top5'));
create unique index if not exists notifications_post_once on public.notifications (user_id, kind, post_id)
  where kind in ('post_like', 'post_comment');
create index if not exists notifications_post_idx on public.notifications (post_id) where post_id is not null;

-- 장소 이름을 같은 것으로 보는 규칙 (앱과 동일: 공백 정리 + 소문자)
create or replace function public.place_key(p text)
returns text language sql immutable set search_path = ''
as $$ select lower(regexp_replace(btrim(coalesce(p, '')), '\s+', ' ', 'g')); $$;

-- 한 글에 대한 좋아요/댓글 알림 (합치기)
create or replace function public._notify_post(p_post uuid, p_actor uuid, p_kind text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare a uuid; ttl text;
begin
  select author_id, left(title, 120) into a, ttl from public.posts where id = p_post;
  if a is null or a = p_actor then return; end if;
  if exists (select 1 from public.user_blocks b where b.blocker_id = a and b.blocked_id = p_actor) then return; end if;
  insert into public.notifications (user_id, kind, post_id, title)
  values (a, p_kind, p_post, ttl)
  on conflict (user_id, kind, post_id) where kind in ('post_like', 'post_comment') do update
    set n = case when public.notifications.is_read then 1 else public.notifications.n + 1 end,
        is_read = false, created_at = now(), title = excluded.title;
end;
$$;

-- TOP5 진입 확인: 이 글의 장소가 지금 TOP5이면, 그 장소의 최근 글 작성자들에게 알림 (사람·장소당 7일에 1번)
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
      select public.place_key(place_name) as pk
      from public.posts
      where not is_hidden and place_name is not null and created_at > now() - interval '7 days'
      group by 1
      order by sum(3 + like_count + comment_count * 2) desc, count(*) desc
      limit 5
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
as $$
begin
  perform public._notify_post(new.post_id, new.user_id, 'post_like');
  perform public._check_top5(new.post_id);
  return new;
end;
$$;
create or replace function public.notify_comment_trg() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform public._notify_post(new.post_id, new.author_id, 'post_comment');
  perform public._check_top5(new.post_id);
  return new;
end;
$$;
create or replace function public.notify_post_top5_trg() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform public._check_top5(new.id);
  return new;
end;
$$;

drop trigger if exists notify_like_trg on public.post_likes;
create trigger notify_like_trg after insert on public.post_likes for each row execute function public.notify_like_trg();
drop trigger if exists notify_comment_trg on public.comments;
create trigger notify_comment_trg after insert on public.comments for each row execute function public.notify_comment_trg();
drop trigger if exists notify_post_top5_trg on public.posts;
create trigger notify_post_top5_trg after insert on public.posts for each row execute function public.notify_post_top5_trg();

-- 내부 함수는 아무도(앱 포함) 직접 부를 수 없게 막습니다
revoke all on function public._notify_post(uuid, uuid, text), public._check_top5(uuid),
  public.notify_like_trg(), public.notify_comment_trg(), public.notify_post_top5_trg() from public, anon, authenticated;
grant execute on function public.place_key(text) to anon, authenticated;
