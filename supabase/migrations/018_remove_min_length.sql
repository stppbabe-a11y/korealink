-- 018 | 글/모임 최소 글자수 제한 해제 (제목·내용 1자 이상이면 작성 가능). 최대 글자수는 그대로입니다.
alter table public.posts   drop constraint if exists posts_title_len;
alter table public.posts   drop constraint if exists posts_body_len;
alter table public.posts   add constraint posts_title_len check (char_length(btrim(title)) between 1 and 120);
alter table public.posts   add constraint posts_body_len  check (char_length(btrim(body))  between 1 and 5000);
alter table public.meetups drop constraint if exists meetups_title_len;
alter table public.meetups drop constraint if exists meetups_desc_len;
alter table public.meetups add constraint meetups_title_len check (char_length(btrim(title)) between 1 and 80);
alter table public.meetups add constraint meetups_desc_len  check (char_length(btrim(description)) between 1 and 1500);
