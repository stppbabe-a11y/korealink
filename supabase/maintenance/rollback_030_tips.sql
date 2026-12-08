-- 롤백 030 (꿀팁 되돌리기): Supabase > SQL Editor 에서 실행. 재실행 안전.
-- 1) 꿀팁 글을 지우지 않고 기존 카테고리 'other'(기타)로 옮김  2) 허용값을 옛 8개로 되돌림
-- ※ 꿀팁 글을 아예 지우고 싶으면 아래 update 대신: delete from public.posts where category like 'tip\_%';
update public.posts set category = 'other' where category like 'tip\_%';
alter table public.posts drop constraint if exists posts_category_chk;
alter table public.posts add constraint posts_category_chk check (category in
  ('sightseeing', 'food', 'nature', 'nightlife', 'culture', 'shopping', 'transport', 'other'));
