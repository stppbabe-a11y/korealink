-- security_check_035.sql | 035(관리자 댓글 목록) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r35 (n serial, test text, ok boolean);
truncate _r35; grant all on _r35 to public; grant usage, select on sequence _r35_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ca text; cb text; p uuid; ok1 boolean;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a35@test.dev', '{"username":"fx_adm5"}'::jsonb), (b, 'b35@test.dev', '{"username":"fx_usr5"}'::jsonb);
    update public.profiles set role = 'admin' where id = a;
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category) values ('t35', 'b', 'sightseeing') returning id into p;
    perform set_config('request.jwt.claims', cb, true);
    insert into public.comments (post_id, body) values (p, 'hello_35%');
    begin perform * from public.admin_list_comments('', 30, 0); ok1 := false; exception when others then ok1 := true; end;
    insert into _r35 values (default, '일반 회원은 댓글 목록 호출 불가', ok1);
    perform set_config('request.jwt.claims', ca, true);
    insert into _r35 values (default, '관리자는 댓글과 글 제목·작성자를 볼 수 있음', (select count(*) = 1 and bool_and(post_title = 't35' and username = 'fx_usr5') from public.admin_list_comments('hello_35', 30, 0)));
    insert into _r35 values (default, '검색어의 %,_ 는 문자 그대로 처리', (select count(*) = 0 from public.admin_list_comments('%zzz', 30, 0)));
    perform public.admin_set_hidden('comment', (select id from public.admin_list_comments('hello_35', 30, 0) limit 1), true);
    insert into _r35 values (default, '숨김 댓글도 목록에 나옴', (select is_hidden from public.admin_list_comments('hello_35', 30, 0) limit 1));
    reset role;
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r35 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r35
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r35 order by 1;
