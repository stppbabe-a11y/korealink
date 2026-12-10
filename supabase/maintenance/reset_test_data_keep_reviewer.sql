-- reset_test_data_keep_reviewer.sql | 출시 전 테스트 데이터 전체 초기화 (관리자 + 심사용 계정 korealinkreviewer@gmail.com 은 남기고 나머지 전부 삭제)
--   * 먼저 reset_preview_keep_reviewer.sql 로 "누가 남는지" 확인한 뒤 실행하세요. 되돌릴 수 없습니다.
--   * 테이블/구조/RLS/함수/채팅방(chat_rooms)/지역/행사 정보(kto_events)는 그대로. DROP 없음. RLS 끄지 않음.
--   * 관리자(role='admin') 계정이 하나도 없으면 아무것도 지우지 않고 멈춥니다.
--   * 한 번에 실행되고, 중간에 오류가 나면 전부 취소됩니다 (트랜잭션).
--   * 사진 파일(Storage)은 이 SQL로 지우지 않습니다 → 대시보드 Storage 에서 "Empty bucket" (안내서 참고).
begin;
do $$
begin
  if not exists (select 1 from public.profiles where role = 'admin') then
    raise exception '관리자 계정이 없어 중단합니다 (아무것도 삭제하지 않았습니다)';
  end if;
  if not exists (select 1 from auth.users where lower(email) = 'korealinkreviewer@gmail.com') then
    raise exception '심사용 계정(korealinkreviewer@gmail.com)이 없어 중단합니다 (아무것도 삭제하지 않았습니다)';
  end if;
end $$;

delete from public.notifications;
delete from public.reports;
delete from public.point_log;
delete from public.user_points;
delete from public.meetups;   -- 모임 채팅·참가·후기는 모임이 지워질 때 함께 지워짐 (방장 보호 규칙 때문에 참가 기록을 먼저 지우면 안 됨)
delete from public.comment_likes;
delete from public.post_likes;
delete from public.comments;
delete from public.posts;
delete from public.chat_messages;
delete from public.translations;      -- 번역 결과 캐시 (테스트 글 번역본)
delete from public.translate_usage;   -- 하루 번역 횟수 기록

-- 관리자와 심사용 계정을 뺀 모든 계정 삭제 (프로필·비공개정보·로그인 연동 기록은 연쇄 삭제)
delete from auth.users where id not in (select id from public.profiles where role = 'admin' union select id from auth.users where lower(email) = 'korealinkreviewer@gmail.com');

-- 남은 계정의 프로필 사진 경로 비우기 (사진 파일을 곧 비우므로 깨진 링크 방지) — 출시 후 다시 올리면 됨
update public.profiles set avatar_path = null where avatar_path is not null;

commit;

select 'users(관리자+심사용만 남아야 함)' as item, count(*)::text as n from auth.users
union all select 'profiles', count(*)::text from public.profiles
union all select 'posts', count(*)::text from public.posts
union all select 'comments', count(*)::text from public.comments
union all select 'meetups', count(*)::text from public.meetups
union all select 'meetup_reviews', count(*)::text from public.meetup_reviews
union all select 'chat_messages', count(*)::text from public.chat_messages
union all select 'notifications', count(*)::text from public.notifications
union all select 'translations', count(*)::text from public.translations
union all select 'chat_rooms(유지)', count(*)::text from public.chat_rooms
union all select 'kto_events(유지)', count(*)::text from public.kto_events
union all select '사진 파일 post-images(0 되어야 함)', count(*)::text from storage.objects where bucket_id='post-images'
union all select '사진 파일 avatars(0 되어야 함)', count(*)::text from storage.objects where bucket_id='avatars';
