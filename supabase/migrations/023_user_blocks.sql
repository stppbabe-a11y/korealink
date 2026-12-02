-- =====================================================================
-- 023_user_blocks.sql | 사용자 차단 (구글 플레이 "사용자 작성 콘텐츠" 정책 대응)
--   * 내가 차단한 회원의 글/댓글/채팅/모임 채팅/모임/후기가 "나에게만" 보이지 않습니다. 상대에게는 알리지 않습니다.
--   * 서버(RLS)가 걸러 주므로 목록·상세·실시간 어디서나 동일하게 숨겨집니다. 관리자는 신고 처리를 위해 예외로 모두 봅니다.
--   * 차단/해제는 서버 함수로만 합니다. 게스트·정지된 계정은 차단할 수 없고, 본인 차단 불가, 최대 200명.
-- 여러 번 실행해도 안전합니다.
-- =====================================================================
create table if not exists public.user_blocks (
  blocker_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint user_blocks_not_self check (blocker_id <> blocked_id)
);
create index if not exists user_blocks_blocked_idx on public.user_blocks (blocked_id);

alter table public.user_blocks enable row level security;
revoke all on public.user_blocks from anon, authenticated;
grant select on public.user_blocks to authenticated;                      -- 쓰기는 아래 함수로만
drop policy if exists user_blocks_select_own on public.user_blocks;
create policy user_blocks_select_own on public.user_blocks for select to authenticated
  using (blocker_id = (select auth.uid()));

-- "지금 보는 사람이 이 작성자를 차단했는가?" (관리자는 항상 false = 모두 봄)
create or replace function public.hidden_by_block(p_author uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select p_author is not null
     and (select auth.uid()) is not null
     and exists (select 1 from public.user_blocks b where b.blocker_id = (select auth.uid()) and b.blocked_id = p_author)
     and not public.is_admin();
$$;

-- 차단
create or replace function public.block_user(p_user uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := (select auth.uid());
begin
  if me is null or coalesce((select (auth.jwt() ->> 'is_anonymous')::boolean), false) then
    raise exception 'login_required';
  end if;
  if not public.can_write() then raise exception 'not_allowed'; end if;
  if p_user is null or p_user = me then raise exception 'invalid_target'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then raise exception 'invalid_target'; end if;
  if (select count(*) from public.user_blocks where blocker_id = me) >= 200 then raise exception 'block_limit'; end if;
  insert into public.user_blocks (blocker_id, blocked_id) values (me, p_user) on conflict do nothing;
end;
$$;

-- 차단 해제
create or replace function public.unblock_user(p_user uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.user_blocks where blocker_id = (select auth.uid()) and blocked_id = p_user;
end;
$$;

-- 내가 차단한 사람 목록 (프로필 화면의 "차단한 회원")
create or replace function public.my_blocked_users()
returns table (id uuid, username text, display_name text, avatar_path text, blocked_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.username, p.display_name, p.avatar_path, b.created_at
  from public.user_blocks b join public.profiles p on p.id = b.blocked_id
  where b.blocker_id = (select auth.uid())
  order by b.created_at desc;
$$;

revoke all on function public.block_user(uuid), public.unblock_user(uuid), public.my_blocked_users() from public, anon;
grant execute on function public.block_user(uuid), public.unblock_user(uuid), public.my_blocked_users() to authenticated;
grant execute on function public.hidden_by_block(uuid) to anon, authenticated;     -- 보안 규칙(RLS)이 사용

-- 차단한 회원의 콘텐츠 숨기기: "제한형(restrictive)" 규칙이라 기존 열람 규칙에 AND 로 겹쳐집니다
drop policy if exists posts_not_blocked on public.posts;
create policy posts_not_blocked on public.posts as restrictive for select using (not public.hidden_by_block(author_id));
drop policy if exists comments_not_blocked on public.comments;
create policy comments_not_blocked on public.comments as restrictive for select using (not public.hidden_by_block(author_id));
drop policy if exists chat_messages_not_blocked on public.chat_messages;
create policy chat_messages_not_blocked on public.chat_messages as restrictive for select using (not public.hidden_by_block(author_id));
drop policy if exists mmsg_not_blocked on public.meetup_messages;
create policy mmsg_not_blocked on public.meetup_messages as restrictive for select using (not public.hidden_by_block(author_id));
drop policy if exists meetups_not_blocked on public.meetups;
create policy meetups_not_blocked on public.meetups as restrictive for select using (not public.hidden_by_block(host_id));
drop policy if exists mr_not_blocked on public.meetup_reviews;
create policy mr_not_blocked on public.meetup_reviews as restrictive for select using (not public.hidden_by_block(author_id));
