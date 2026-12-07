-- security_check_026.sql | 026(조회수) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r26 (n serial, test text, ok boolean);
truncate _r26; grant all on _r26 to public; grant usage, select on sequence _r26_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); p uuid; ok1 boolean; ca text; cb text;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a26@test.dev', '{"username":"v_a"}'::jsonb), (b, 'b26@test.dev', '{"username":"v_b"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category, place_name, lat, lng) values ('V trip', 'nice', 'sightseeing', 'Gamcheon  Village', 35.1, 129.0) returning id into p;
    perform public.record_post_view(p);
    insert into _r26 values (default, '내 글을 내가 열어도 조회수가 오른다', (select view_count = 1 from public.posts where id = p));
    perform set_config('request.jwt.claims', cb, true);
    perform public.record_post_view(p); perform public.record_post_view(p);
    insert into _r26 values (default, '같은 사람이 20초 안에 연달아 열면 1번만', (select view_count = 2 from public.posts where id = p));
    perform set_config('request.jwt.claims', '{"role":"anon"}', true); set local role anon;
    perform public.record_post_view(p, 'abcdef0123456789abcd'); perform public.record_post_view(p, 'abcdef0123456789abcd');
    perform public.record_post_view(p, 'bad key!'); perform public.record_post_view(p, null);
    insert into _r26 values (default, '비회원은 기기번호로 세고(연달아 1번), 잘못된 번호는 무시', (select view_count = 3 from public.posts where id = p));
    insert into _r26 values (default, 'TOP: 장소 공백 달라도 합쳐서 조회수 3', (select views = 3 and posts = 1 from public.top_places_by_views(7, 5) limit 1));
    begin update public.posts set view_count = 999 where id = p; ok1 := false; exception when others then ok1 := true; end;
    insert into _r26 values (default, '조회수를 직접 고칠 수 없다', ok1);
    begin perform count(*) from public.post_views; ok1 := false; exception when others then ok1 := true; end;
    insert into _r26 values (default, '조회 기록 표는 직접 못 읽는다', ok1);
    begin perform public._check_top5(p); ok1 := false; exception when others then ok1 := true; end;
    insert into _r26 values (default, '내부 함수는 직접 못 부른다', ok1);
    reset role;
    insert into _r26 values (default, '조회수 TOP5에 오르면 글쓴이에게 알림 1개', (select count(*) = 1 from public.notifications where user_id = a and kind = 'post_top5'));
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r26 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r26
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r26 order by 1;
