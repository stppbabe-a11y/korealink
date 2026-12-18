-- security_check_034.sql | 034(최종 방문 보정) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r34 (n serial, test text, ok boolean);
truncate _r34; grant all on _r34 to public; grant usage, select on sequence _r34_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ca text; cb text; p uuid; ok1 boolean;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a34@test.dev', '{"username":"fx_adm"}'::jsonb), (b, 'b34@test.dev', '{"username":"fx_usr"}'::jsonb);
    update public.profiles set role = 'admin' where id = a;
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category) values ('t', 'b', 'sightseeing') returning id into p;
    perform set_config('request.jwt.claims', cb, true);
    insert into public.post_likes (post_id) values (p);
    begin perform * from public.admin_list_users('', 30, 0, 'recent'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r34 values (default, '일반 회원은 회원 목록 호출 불가', ok1);
    perform set_config('request.jwt.claims', ca, true);
    insert into _r34 values (default, '방문 기록이 없어도 글·좋아요 시각이 최종 방문에 반영', (select last_seen_at is not null and last_seen_at >= last_post_at from public.admin_list_users('fx_adm', 30, 0, 'recent') limit 1));
    insert into _r34 values (default, '좋아요만 누른 회원도 최종 방문이 비어 있지 않음', (select last_seen_at is not null from public.admin_list_users('fx_usr', 30, 0, 'recent') limit 1));
    insert into _r34 values (default, '24시간 내 접속 수에 반영', (select active_24h >= 2 from public.admin_user_stats()));
    begin perform public._member_last_activity(a); ok1 := false; exception when others then ok1 := true; end;
    insert into _r34 values (default, '내부 함수는 앱에서 호출 불가', ok1);
    reset role;
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r34 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r34
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r34 order by 1;
