-- security_check_031.sql | 031(관리자 회원 현황) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r31 (n serial, test text, ok boolean);
truncate _r31; grant all on _r31 to public; grant usage, select on sequence _r31_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ca text; cb text; ok1 boolean; t1 timestamptz;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a31@test.dev', '{"username":"adm_a"}'::jsonb), (b, 'b31@test.dev', '{"username":"usr_b"}'::jsonb);
    update public.profiles set role = 'admin' where id = a;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    perform public.touch_last_seen();
    insert into _r31 values (default, '회원이 방문 기록을 남기면 서버에 저장', (select true));
    begin perform count(*) from public.user_activity; ok1 := false; exception when others then ok1 := true; end;
    insert into _r31 values (default, '방문 기록 표는 직접 못 읽는다', ok1);
    begin perform * from public.admin_user_stats(); ok1 := false; exception when others then ok1 := true; end;
    insert into _r31 values (default, '일반 회원은 회원 현황 호출 불가', ok1);
    begin perform * from public.admin_list_users('', 30, 0, 'recent'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r31 values (default, '일반 회원은 회원 목록 호출 불가', ok1);
    perform set_config('request.jwt.claims', ca, true);
    perform public.touch_last_seen();
    insert into public.posts (title, body, category) values ('t', 'b', 'sightseeing');
    insert into _r31 values (default, '관리자: 총 회원수/24시간 활동', (select total >= 2 and active_24h >= 1 from public.admin_user_stats()));
    insert into _r31 values (default, '관리자: 회원별 방문시각·글 수', (select last_seen_at is not null and post_count = 1 from public.admin_list_users('adm_a', 30, 0, 'recent') limit 1));
    reset role;
    select last_seen_at into t1 from public.user_activity where user_id = b;
    insert into _r31 values (default, '방문 기록이 실제로 저장됨', t1 is not null);
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    perform public.touch_last_seen();
    reset role;
    insert into _r31 values (default, '5분 안에는 다시 쓰지 않음', (select last_seen_at = t1 from public.user_activity where user_id = b));
    perform set_config('request.jwt.claims', '{"role":"anon"}', true); set local role anon;
    begin perform public.touch_last_seen(); ok1 := false; exception when others then ok1 := true; end;
    reset role;
    insert into _r31 values (default, '로그인 안 한 사람은 호출 불가', ok1);
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r31 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r31
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r31 order by 1;
