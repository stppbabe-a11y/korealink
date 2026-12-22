-- security_check_036.sql | 036(관리자 회원 이메일) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r36 (n serial, test text, ok boolean);
truncate _r36; grant all on _r36 to public; grant usage, select on sequence _r36_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ca text; cb text; ok1 boolean;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'adm36@test.dev', '{"username":"fx36_adm"}'::jsonb), (b, 'usr36@test.dev', '{"username":"fx36_usr"}'::jsonb);
    update public.profiles set role = 'admin' where id = a;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    begin perform * from public.admin_list_users('', 30, 0, 'recent'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r36 values (default, '일반 회원은 이메일이 든 목록 호출 불가', ok1);
    perform set_config('request.jwt.claims', ca, true);
    insert into _r36 values (default, '관리자는 가입 이메일을 봄', (select email = 'usr36@test.dev' from public.admin_list_users('fx36_usr', 30, 0, 'recent') limit 1));
    insert into _r36 values (default, '이메일로 검색 가능', (select count(*) = 1 from public.admin_list_users('usr36@test', 30, 0, 'recent')));
    reset role; set local role anon;
    begin perform * from public.admin_list_users('', 30, 0, 'recent'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r36 values (default, '비로그인은 호출 불가', ok1);
    reset role;
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r36 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r36
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r36 order by 1;
