-- =====================================================================
-- 022_post_place_text.sql | 커뮤니티 글의 장소도 "이름/주소 글자"로만 적을 수 있게 변경 (모임 021 과 같은 방식)
--   * 지도에서 좌표를 고르지 않아도 글에 장소를 적을 수 있습니다. (lat/lng 는 비어 있어도 됨, 둘 다 있거나 둘 다 없어야 함 = 기존 posts_geo_chk 유지)
--   * 장소 글자 길이: 1~150자 (주소를 길게 적을 수 있도록 100 → 150), "좌표 필수" 조건 제거
--   * 글 화면에서 장소를 누르면 네이버/카카오/구글/OpenStreetMap 에서 그 글자로 검색해 열립니다. (지도 서버 사용 안 함 = 무료)
-- 기존 글(좌표 있음)은 그대로 동작합니다. 여러 번 실행해도 안전합니다.
-- =====================================================================
alter table public.posts drop constraint if exists posts_place_len;
alter table public.posts add constraint posts_place_len check (
  place_name is null or char_length(btrim(place_name)) between 1 and 150);
