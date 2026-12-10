-- =====================================================================
-- 021_meetup_place_text.sql | 모이는 장소를 "이름/주소 글자"로만 적을 수 있게 변경
--   * 지도에서 좌표를 고르지 않아도 모임을 만들 수 있습니다. (lat/lng 는 비어 있어도 됨, 둘 다 있거나 둘 다 없어야 함)
--   * 장소 글자 길이: 1~150자 (주소를 길게 적을 수 있도록 100 → 150)
--   * 모임 화면에서 장소를 누르면 네이버/카카오/구글/OpenStreetMap 에서 그 글자로 검색해 열립니다. (앱은 지도 서버를 쓰지 않음 = 무료)
-- 기존 모임(좌표 있음)은 그대로 동작합니다. 여러 번 실행해도 안전합니다.
-- =====================================================================
alter table public.meetups alter column lat drop not null;
alter table public.meetups alter column lng drop not null;
alter table public.meetups drop constraint if exists meetups_geo_chk;
alter table public.meetups add constraint meetups_geo_chk check (
  (lat is null) = (lng is null) and (lat is null or (lat between -90 and 90 and lng between -180 and 180)));
alter table public.meetups drop constraint if exists meetups_place_len;
alter table public.meetups add constraint meetups_place_len check (char_length(btrim(place_name)) between 1 and 150);
