// categories.js | 게시글 카테고리 목록 (DB 의 posts_category_chk 와 같은 값이어야 합니다)
// 새 카테고리를 추가하려면: 1) 여기에 추가  2) 001_schema.sql 의 posts_category_chk 에 추가
//                          3) js/locales/*.js 에 'cat.<값>' 문구 추가
export const CATEGORIES = ['sightseeing', 'food', 'nature', 'nightlife', 'culture', 'shopping', 'transport', 'other'];
export const isCategory = (v) => CATEGORIES.includes(v);

// ---- 한국 생활 꿀팁 (v061): 같은 posts 표를 쓰고 category 값만 다릅니다 (DB 030 에서 허용값 추가) ----
// 문구 키: cat.<값>, tips.desc_<값 중 tip_ 뒤>   그림: icons/art/<값 중 '_' 를 '-'로>.svg
export const TIP_CATEGORIES = ['tip_transport', 'tip_payment', 'tip_mobile', 'tip_life', 'tip_culture', 'tip_qna'];
export const isTip = (v) => TIP_CATEGORIES.includes(v);
export const TIP_WRITE_CATEGORY = 'tip_life';     // 꿀팁 게시판은 세부 카테고리가 없어서 새 글은 모두 이 값으로 저장 (기존 글의 값은 그대로 보임)
// 꿀팁 글의 지역: 서울/부산/인천/기타(전국 공통 = 지역 비움)
export const TIP_REGIONS = ['seoul', 'busan', 'incheon'];
