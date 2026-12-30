-- security_check_038.sql | 038(가입 경로) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r38 (n serial, test text, ok boolean);
truncate _r38; grant all on _r38 to public; grant usage, select on sequence _r38_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ok1 boolean; ca text; cb text;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a38@test.dev', '{"username":"s_a"}'::jsonb), (b, 'b38@test.dev', '{"username":"s_b"}'::jsonb);
    update public.profiles set created_at = timestamptz '2026-12-31' where id = a;
    update public.profiles set created_at = timestamptz '2026-12-01' where id = b;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    insert into _r38 values (default, '예전 회원에게는 묻지 않는다', not public.should_ask_signup_source());
    perform set_config('request.jwt.claims', ca, true);
    insert into _r38 values (default, '새 회원에게는 묻는다', public.should_ask_signup_source());
    begin perform public.set_signup_source('hacked'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r38 values (default, '목록에 없는 값은 거절', ok1);
    perform public.set_signup_source('reddit');
    insert into _r38 values (default, '한 번 답하면 다시 묻지 않는다', not public.should_ask_signup_source());
    begin perform count(*) from public.signup_sources; ok1 := false; exception when others then ok1 := true; end;
    insert into _r38 values (default, '표는 직접 못 읽는다', ok1);
    begin perform * from public.admin_signup_sources(); ok1 := false; exception when others then ok1 := true; end;
    insert into _r38 values (default, '일반 회원은 통계를 못 본다', ok1);
    reset role;
    perform set_config('request.jwt.claims', '', true);
    update public.profiles set role = 'admin' where id = b;
    set local role authenticated; perform set_config('request.jwt.claims', cb, true);
    insert into _r38 values (default, '관리자는 경로별 인원을 본다', exists (select 1 from public.admin_signup_sources() x where x.source = 'reddit' and x.n >= 1));
    reset role;
    delete from auth.users where id in (a, b);
    insert into _r38 values (default, '탈퇴하면 답도 삭제', not exists (select 1 from public.signup_sources where user_id = a));
  exception when others then
    insert into _r38 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r38
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r38 order by 1;
