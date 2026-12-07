-- security_check_027.sql | 027(글 제목 TOP5) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r27 (n serial, test text, ok boolean);
truncate _r27; grant all on _r27 to public; grant usage, select on sequence _r27_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); p1 uuid; p2 uuid; ok1 boolean; ca text; cb text;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a27@test.dev', '{"username":"t_a"}'::jsonb), (b, 'b27@test.dev', '{"username":"t_b"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category) values ('First title', 'x', 'sightseeing') returning id into p1;
    insert into public.posts (title, body, category) values ('Second title', 'x', 'sightseeing') returning id into p2;
    perform set_config('request.jwt.claims', cb, true);
    perform public.record_post_view(p1); perform public.record_post_view(p2);
    perform set_config('request.jwt.claims', '{"role":"anon"}', true); set local role anon;
    perform public.record_post_view(p2, 'abcdef0123456789abcd');
    insert into _r27 values (default, '글 제목 TOP: 조회수 많은 글이 1위', (select title = 'Second title' and views = 2 from public.top_posts_by_views(7, 5) limit 1));
    insert into _r27 values (default, '글 제목 TOP: 2위는 조회 1', (select count(*) = 2 and min(views) = 1 from public.top_posts_by_views(7, 5)));
    begin perform public._check_top5(p1); ok1 := false; exception when others then ok1 := true; end;
    insert into _r27 values (default, '내부 함수는 직접 못 부른다', ok1);
    reset role;
    insert into _r27 values (default, '내 글이 TOP5에 들면 글쓴이에게 글 제목으로 알림', (select count(*) = 2 and bool_and(title in ('First title', 'Second title')) from public.notifications where user_id = a and kind = 'post_top5'));
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r27 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r27
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r27 order by 1;
