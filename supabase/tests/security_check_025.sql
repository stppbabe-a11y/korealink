-- security_check_025.sql | 025(내 글 알림) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r25 (n serial, test text, ok boolean);
truncate _r25; grant all on _r25 to public; grant usage, select on sequence _r25_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid(); p uuid; ok1 boolean; cnt int;
  ca text; cb text; cc text;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text; cc := json_build_object('sub', c, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a25@test.dev', '{"username":"n_a"}'::jsonb), (b, 'b25@test.dev', '{"username":"n_b"}'::jsonb), (c, 'c25@test.dev', '{"username":"n_c"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category, place_name, lat, lng) values ('Haeundae trip', 'nice', 'sightseeing', 'Haeundae Beach', 35.1, 129.1) returning id into p;
    insert into _r25 values (default, '내 글을 쓰면 내게 알림이 없다(TOP5는 본인 글 알림 1개만 가능)', (select count(*) from public.notifications where kind <> 'post_top5') = 0);
    insert into _r25 values (default, '장소가 있는 새 글은 TOP5(5개 미만)이므로 작성자에게 TOP5 알림 1개', (select count(*) from public.notifications where kind = 'post_top5' and user_id = a) = 1);
    perform set_config('request.jwt.claims', cb, true);
    insert into public.post_likes (post_id) values (p);
    perform set_config('request.jwt.claims', ca, true);
    insert into _r25 values (default, '남이 좋아요 누르면 글쓴이에게 알림 1개', (select count(*) from public.notifications where kind = 'post_like' and user_id = a and n = 1 and not is_read) = 1);
    perform set_config('request.jwt.claims', cc, true);
    insert into public.post_likes (post_id) values (p);
    insert into public.comments (post_id, body) values (p, 'hello');
    perform set_config('request.jwt.claims', ca, true);
    insert into _r25 values (default, '좋아요 알림은 합쳐져 n=2', (select n = 2 and count(*) = 1 from public.notifications where kind = 'post_like' and user_id = a group by n));
    insert into _r25 values (default, '댓글 알림 생성', (select count(*) from public.notifications where kind = 'post_comment' and user_id = a) = 1);
    insert into public.post_likes (post_id) values (p);
    insert into public.comments (post_id, body) values (p, 'self');
    insert into _r25 values (default, '내 글에 내가 한 좋아요/댓글은 알림 없음', (select count(*) from public.notifications where kind = 'post_comment' and user_id = a and n = 1) = 1);
    insert into _r25 values (default, 'TOP5 알림은 7일에 한 번만(중복 없음)', (select count(*) from public.notifications where kind = 'post_top5' and user_id = a) = 1);
    begin insert into public.notifications (user_id, kind, title) values (a, 'post_like', 'fake'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r25 values (default, '사용자가 직접 가짜 알림을 만들 수 없다', ok1);
    begin perform public._notify_post(p, b, 'post_like'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r25 values (default, '내부 함수를 앱에서 직접 부를 수 없다', ok1);
    perform set_config('request.jwt.claims', cb, true);
    insert into _r25 values (default, '남의 알림은 볼 수 없다', (select count(*) from public.notifications where user_id = a) = 0);
    reset role;
    delete from auth.users where id in (a, b, c);
  exception when others then
    insert into _r25 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r25
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r25 order by 1;
