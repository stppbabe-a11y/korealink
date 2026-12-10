-- =====================================================================
-- 019_remove_avatar_use_photo.sql | 캐릭터 아바타 기능 제거 → 프로필 "사진"만 사용
--   - 아바타 저장 함수(save_avatar)와 가격 함수, 아바타 설정 칸(avatar_cfg)을 지웁니다.
--   - 프로필 사진은 기존 avatar_path 칸 + avatars 저장소를 그대로 씁니다. (파일은 본인 폴더에만 올릴 수 있음: 003 규칙)
--   - avatar_path 에는 "내 폴더 안의 사진 파일 경로"만 저장할 수 있게 제한합니다. (남의 사진/이상한 주소 방지)
-- 여러 번 실행해도 안전합니다.
-- =====================================================================

-- 1) my_points 에서 아바타 가격 항목 빼기 (먼저 바꿔야 가격 함수를 지울 수 있음)
create or replace function public.my_points() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'points', coalesce(up.points, 0),
    'checked_in_today', coalesce(up.last_checkin = (now() at time zone 'Asia/Seoul')::date, false))
  from (select (select auth.uid()) as uid) me
  left join public.user_points up on up.user_id = me.uid;
$$;

-- 2) 아바타 함수/설정 칸 삭제
drop function if exists public.save_avatar(text);
drop function if exists public.avatar_change_cost();
alter table public.profiles drop constraint if exists profiles_avatar_cfg_chk;
alter table public.profiles drop column if exists avatar_cfg;

-- 3) 프로필 사진 경로 규칙: "<내 id>/p<랜덤32자>.webp 또는 .jpg" 형태만 허용
update public.profiles set avatar_path = null
 where avatar_path is not null
   and (avatar_path !~ '^[0-9a-f-]{36}/p[0-9a-f]{32}\.(webp|jpg)$' or split_part(avatar_path, '/', 1) <> id::text);
alter table public.profiles drop constraint if exists profiles_avatar_path_chk;
alter table public.profiles add constraint profiles_avatar_path_chk
  check (avatar_path is null or (avatar_path ~ '^[0-9a-f-]{36}/p[0-9a-f]{32}\.(webp|jpg)$' and split_part(avatar_path, '/', 1) = id::text));
