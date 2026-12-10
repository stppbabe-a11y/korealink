-- =====================================================================
-- 020_meetup_reviews.sql | 모임 후기 + 사진 (모임 시작 시각이 지난 뒤에만)
--
-- 규칙 (쉽게 설명)
--   * 후기를 쓸 수 있는 사람: 그 모임의 방장, 또는 "참여 확정(joined)"된 사람. (그 외 사람은 읽기만 가능)
--   * 쓸 수 있는 때: 모임 시작 시각 이후 ~ 30일 이내. (취소/숨김 모임은 불가)
--   * 한 사람이 한 모임에 후기 1개, 글 1~500자, 사진 최대 3장. (앱이 사진을 작게 줄여서 올림 → 저장공간 절약)
--   * 사진 경로는 "내 폴더 안의 파일"만 허용 (남의 사진/외부 주소 불가)
--   * 후기 수정은 없음(지우고 다시 쓰기). 지우기: 본인, 방장, 관리자.
--   * 읽기: 누구나(로그인 안 해도) — 단, 숨김 처리된 모임의 후기는 안 보임.
--   * 게스트 계정은 쓸 수 없음.
-- 여러 번 실행해도 안전합니다.
-- =====================================================================
create table if not exists public.meetup_reviews (
  id         uuid primary key default gen_random_uuid(),
  meetup_id  uuid not null,
  author_id  uuid not null default auth.uid(),
  body       text not null,
  images     text[] not null default '{}',
  created_at timestamptz not null default now(),
  constraint meetup_reviews_meetup_fkey    foreign key (meetup_id) references public.meetups (id) on delete cascade,
  constraint meetup_reviews_author_id_fkey foreign key (author_id) references public.profiles (id) on delete cascade,
  constraint meetup_reviews_one_each       unique (meetup_id, author_id),
  constraint meetup_reviews_body_len       check (char_length(btrim(body)) between 1 and 500),
  constraint meetup_reviews_images_max     check (coalesce(array_length(images, 1), 0) <= 3)
);
create index if not exists meetup_reviews_meetup_idx on public.meetup_reviews (meetup_id, created_at desc);

-- 쓰기 규칙 검사 (모든 규칙은 서버가 강제: 앱을 우회해도 소용없음)
create or replace function public.meetup_reviews_rules() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare m record; p text;
begin
  select host_id, starts_at, is_cancelled, is_hidden into m from public.meetups where id = new.meetup_id;
  if not found or m.is_hidden or m.is_cancelled then raise exception 'review_closed' using errcode = '22023'; end if;
  if m.starts_at > now() then raise exception 'review_not_yet' using errcode = '22023'; end if;
  if now() > m.starts_at + interval '30 days' then raise exception 'review_closed' using errcode = '22023'; end if;
  if m.host_id <> new.author_id and not exists (
       select 1 from public.meetup_members where meetup_id = new.meetup_id and user_id = new.author_id and status = 'joined') then
    raise exception 'review_not_member' using errcode = '42501';
  end if;
  new.body := btrim(new.body);
  foreach p in array coalesce(new.images, '{}') loop
    if p !~ '^[0-9a-f-]{36}/n[0-9a-f]{32}\.(webp|jpg)$' or split_part(p, '/', 1) <> new.author_id::text then
      raise exception 'bad_image_path' using errcode = '22023';
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists meetup_reviews_rules_trg on public.meetup_reviews;
create trigger meetup_reviews_rules_trg before insert on public.meetup_reviews
  for each row execute function public.meetup_reviews_rules();

-- 접근 권한
alter table public.meetup_reviews enable row level security;
revoke all on public.meetup_reviews from anon, authenticated;
grant select on public.meetup_reviews to anon, authenticated;
grant insert (meetup_id, body, images) on public.meetup_reviews to authenticated;
grant delete on public.meetup_reviews to authenticated;

drop policy if exists mr_select on public.meetup_reviews;
create policy mr_select on public.meetup_reviews for select to anon, authenticated
  using (exists (select 1 from public.meetups m where m.id = meetup_id));          -- 보이는 모임의 후기만 (숨김 모임은 meetups 규칙이 막음)
drop policy if exists mr_insert on public.meetup_reviews;
create policy mr_insert on public.meetup_reviews for insert to authenticated
  with check (author_id = (select auth.uid()) and public.can_write());
drop policy if exists mr_no_guest on public.meetup_reviews;
create policy mr_no_guest on public.meetup_reviews as restrictive for insert to authenticated
  with check (not public.is_guest());
drop policy if exists mr_delete on public.meetup_reviews;
create policy mr_delete on public.meetup_reviews for delete to authenticated
  using (author_id = (select auth.uid()) or public.is_meetup_host(meetup_id) or public.is_admin());

revoke all on function public.meetup_reviews_rules() from public, anon, authenticated;
