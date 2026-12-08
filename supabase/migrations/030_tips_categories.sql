-- 030 | 한국 생활 꿀팁: posts.category 허용값에 꿀팁 6개 추가 (새 표/새 칸 없음, 재실행 안전)
--   tip_transport(교통) tip_payment(결제) tip_mobile(휴대폰) tip_life(생활) tip_culture(문화·에티켓) tip_qna(질문·답변)
--   지역은 기존 posts.region 을 그대로 사용 (서울/부산/인천, 그 외·전국 공통은 비워 둠 = "기타")
alter table public.posts drop constraint if exists posts_category_chk;
alter table public.posts add constraint posts_category_chk check (category in
  ('sightseeing', 'food', 'nature', 'nightlife', 'culture', 'shopping', 'transport', 'other',
   'tip_transport', 'tip_payment', 'tip_mobile', 'tip_life', 'tip_culture', 'tip_qna'));
