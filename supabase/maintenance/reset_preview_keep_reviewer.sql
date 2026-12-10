-- reset_preview_keep_reviewer.sql | 초기화 "미리보기" — 읽기만 합니다. (아무것도 지우지 않음)
-- 사용법: Supabase > SQL Editor > New query 에 붙여넣기 > Run. 결과 표 2개가 나옵니다(아래 표부터 확인).
-- ① 남게 될 계정 목록(관리자 + 심사용 korealinkreviewer@gmail.com)  ② 지워질 데이터 개수
select 'KEEP(남음)' as kind, u.id, p.username, p.role, u.email, u.created_at
  from auth.users u left join public.profiles p on p.id = u.id
 where u.id in (select id from public.profiles where role = 'admin' union select id from auth.users where lower(email) = 'korealinkreviewer@gmail.com');

select 'users 전체' as item, count(*)::text as n from auth.users
union all select '  └ 지워질 회원(관리자·심사용 제외)', count(*)::text from auth.users where id not in (select id from public.profiles where role = 'admin' union select id from auth.users where lower(email) = 'korealinkreviewer@gmail.com')
union all select 'posts', count(*)::text from public.posts
union all select 'comments', count(*)::text from public.comments
union all select 'meetups', count(*)::text from public.meetups
union all select 'meetup_reviews', count(*)::text from public.meetup_reviews
union all select 'chat_messages', count(*)::text from public.chat_messages
union all select 'notifications', count(*)::text from public.notifications
union all select 'reports', count(*)::text from public.reports
union all select 'translations(캐시)', count(*)::text from public.translations
union all select '사진 파일 post-images', count(*)::text from storage.objects where bucket_id='post-images'
union all select '사진 파일 avatars', count(*)::text from storage.objects where bucket_id='avatars'
union all select 'kto_events(유지됨)', count(*)::text from public.kto_events
union all select 'chat_rooms(유지됨)', count(*)::text from public.chat_rooms;
