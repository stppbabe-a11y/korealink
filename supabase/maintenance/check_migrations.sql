-- check_migrations.sql | "SQL 적용 확인" — 읽기만 하는 점검입니다. (아무것도 바꾸지 않음)
-- 사용법: Supabase > SQL Editor > New query 에 전체 붙여넣기 > Run
-- 결과 표에서 result 칸이 전부 OK 면 정상입니다. MISSING 이 있으면 그 번호의 SQL 파일을 실행하세요.
select * from (
  select 1 as n, '013 행사 홈페이지 칸' as item,
         case when exists (select 1 from information_schema.columns where table_schema='public' and table_name='kto_events' and column_name='homepage') then 'OK' else 'MISSING → 013 실행' end as result
  union all
  select 2, '016 게스트 채팅 정리 함수',
         case when exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='purge_guest_chat') then 'OK' else 'MISSING → 016 실행' end
  union all
  select 3, '017 번역 저장 표 (translations)',
         case when to_regclass('public.translations') is not null then 'OK' else 'MISSING → 017 실행' end
  union all
  select 4, '017 번역 하루 한도 표 (translate_usage)',
         case when to_regclass('public.translate_usage') is not null then 'OK' else 'MISSING → 017 실행' end
  union all
  select 5, '017 번역 한도 함수 (translate_use)',
         case when exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='translate_use') then 'OK' else 'MISSING → 017 실행' end
  union all
  select 6, '018 글 최소 글자수 해제 (글 제목/내용)',
         case when (select count(*) from pg_constraint where conname in ('posts_title_len','posts_body_len') and pg_get_constraintdef(oid) like '%>= 1)%') = 2 then 'OK' else 'MISSING → 018 실행' end
  union all
  select 7, '018 모임 최소 글자수 해제 (모임 제목/설명)',
         case when (select count(*) from pg_constraint where conname in ('meetups_title_len','meetups_desc_len') and pg_get_constraintdef(oid) like '%>= 1)%') = 2 then 'OK' else 'MISSING → 018 실행' end
  union all
  -- ===== 019 : 아바타 제거 → 프로필 사진 =====
  select 8, '019 아바타 설정 칸(avatar_cfg) 삭제됨',
         case when not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='avatar_cfg') then 'OK' else 'MISSING → 019 실행' end
  union all
  select 9, '019 아바타 저장 함수(save_avatar) 삭제됨',
         case when not exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('save_avatar','avatar_change_cost')) then 'OK' else 'MISSING → 019 실행' end
  union all
  select 10, '019 프로필 사진 경로 규칙(profiles_avatar_path_chk)',
         case when exists (select 1 from pg_constraint where conname='profiles_avatar_path_chk') then 'OK' else 'MISSING → 019 실행' end
  union all
  -- ===== 020 : 모임 후기 =====
  select 11, '020 후기 표 (meetup_reviews)',
         case when to_regclass('public.meetup_reviews') is not null then 'OK' else 'MISSING → 020 실행' end
  union all
  select 12, '020 후기 규칙 트리거 (meetup_reviews_rules_trg)',
         case when exists (select 1 from pg_trigger where tgname='meetup_reviews_rules_trg' and not tgisinternal) then 'OK' else 'MISSING → 020 실행' end
  union all
  select 13, '020 후기 표 보안(RLS) 켜짐',
         case when exists (select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname='meetup_reviews' and c.relrowsecurity) then 'OK' else 'MISSING → 020 실행' end
  union all
  select 14, '020 후기 규칙(정책) 3개 이상 (읽기/쓰기/삭제)',
         case when (select count(*) from pg_policies where schemaname='public' and tablename='meetup_reviews') >= 3 then 'OK' else 'MISSING → 020 실행' end
  union all
  -- ===== 021 : 모임 장소 글자 =====
  select 15, '021 모임 좌표(lat) 비워도 됨',
         case when exists (select 1 from information_schema.columns where table_schema='public' and table_name='meetups' and column_name='lat' and is_nullable='YES') then 'OK' else 'MISSING → 021 실행' end
  union all
  select 16, '021 모임 장소 글자 150자 규칙',
         case when exists (select 1 from pg_constraint where conname='meetups_place_len' and pg_get_constraintdef(oid) like '%150%') then 'OK' else 'MISSING → 021 실행' end
  union all
  select 17, '021 좌표 둘 다 있거나 둘 다 없어야 함 규칙',
         case when exists (select 1 from pg_constraint where conname='meetups_geo_chk') then 'OK' else 'MISSING → 021 실행' end
  union all
  -- ===== 022 : 글 장소 글자 =====
  select 21, '022 글 장소 글자 150자 + 좌표 없이 가능 규칙',
         case when exists (select 1 from pg_constraint where conname='posts_place_len' and pg_get_constraintdef(oid) like '%150%' and pg_get_constraintdef(oid) not like '%lat IS NOT NULL%') then 'OK' else 'MISSING → 022 실행' end
  union all
  -- ===== 023 : 사용자 차단 =====
  select 22, '023 차단 표 + 차단 함수',
         case when to_regclass('public.user_blocks') is not null and exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='block_user') then 'OK' else 'MISSING → 023 실행' end
  union all
  select 23, '023 차단한 회원 콘텐츠 숨김 규칙 6개 (글/댓글/채팅/모임채팅/모임/후기)',
         case when (select count(*) from pg_policies where schemaname='public' and policyname in ('posts_not_blocked','comments_not_blocked','chat_messages_not_blocked','mmsg_not_blocked','meetups_not_blocked','mr_not_blocked')) = 6 then 'OK' else 'MISSING → 023 실행' end
  union all
  select 24, '024 인기 검색어 표 + 함수 (search_log, log_search, popular_searches)',
         case when to_regclass('public.search_log') is not null
               and exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='log_search')
               and exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='popular_searches')
              then 'OK' else 'MISSING → 024 실행' end
  union all
  -- ===== 공통 : 사진 저장소 / 보안 =====
  select 18, '사진 저장소 2개 (post-images, avatars)',
         case when (select count(*) from storage.buckets where id in ('post-images','avatars')) = 2 then 'OK' else 'MISSING → 003 실행' end
  union all
  select 19, '보안: RLS 꺼진 테이블 수 (0 이어야 정상)',
         case when (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity) = 0 then 'OK' else 'DANGER → 알려 주세요' end
  union all
  select 20, '관리자 계정(role=admin) 1명 이상',
         case when exists (select 1 from public.profiles where role='admin') then 'OK' else 'MISSING → 관리자 지정 필요' end
) t order by n;

-- 025 (내 글 알림): 아래가 true 면 적용됨
select '025 내 글 알림' as item, exists (select 1 from pg_trigger where tgname = 'notify_like_trg') as applied;

-- 026 (조회수): 아래가 true 면 적용됨
select '026 조회수' as item, exists (select 1 from pg_proc where proname = 'record_post_view') as applied;

-- 027 (조회수 TOP5를 글 제목으로): 아래가 true 면 적용됨
select '027 글 제목 TOP5' as item, exists (select 1 from pg_proc where proname = 'top_posts_by_views') as applied;

-- 028 (조회수 매번 올리기): 아래가 true 면 적용됨
select '028 조회수 매번' as item, exists (select 1 from information_schema.columns where table_name = 'post_views' and column_name = 'id') as applied;

-- 037 (조회수 무조건 올리기): 아래가 true 면 적용됨
select '037 조회수 무조건' as item, exists (select 1 from pg_proc where proname = 'record_post_view' and position('20 seconds' in prosrc) = 0 and position('a0000000000000000' in prosrc) > 0) as applied;

-- 038 (가입 경로): 아래가 true 면 적용됨
select '038 가입 경로' as item, to_regclass('public.signup_sources') is not null as applied;

-- 029 (장소 좌표 변환): 아래가 true 면 적용됨
select '029 지도 좌표 변환' as item, exists (select 1 from pg_proc where proname = 'geocode_use') as applied;

-- 031 (관리자 회원 현황·최종 방문): 아래가 true 면 적용됨
select '031 관리자 회원 현황' as item, exists (select 1 from pg_proc where proname = 'admin_user_stats') as applied;

-- 032 (관리자 회원 좋아요 수): 아래가 true 면 적용됨
select '032 관리자 회원 좋아요' as item, exists (select 1 from information_schema.parameters where specific_schema = 'public' and parameter_name = 'like_count' and parameter_mode = 'OUT') as applied;

-- 033 (관리자 회원 정렬): 아래가 true 면 적용됨
select '033 관리자 회원 정렬' as item, exists (select 1 from information_schema.parameters where specific_schema = 'public' and parameter_name = 'last_post_at' and parameter_mode = 'OUT') as applied;

-- 034 (최종 방문 보정): 아래가 true 면 적용됨
select '034 최종 방문 보정' as item, exists (select 1 from pg_proc where proname = '_member_last_activity') as applied;

-- 035 (관리자 댓글 탭): 아래가 true 면 적용됨
select '035 관리자 댓글 탭' as item, exists (select 1 from pg_proc where proname = 'admin_list_comments') as applied;

-- 036 (관리자 회원 이메일 표시): 아래가 true 면 적용됨
select '036 관리자 회원 이메일' as item, exists (select 1 from information_schema.parameters where specific_schema = 'public' and parameter_name = 'email' and parameter_mode = 'OUT') as applied;
