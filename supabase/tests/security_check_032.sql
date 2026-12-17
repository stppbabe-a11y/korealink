-- security_check_032.sql | 032(관리자 회원 좋아요 수) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r32 (n serial, test text, ok boolean);
truncate _r32; grant all on _r32 to public; grant usage, select on sequence _r32_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ca text; cb text; p uuid; ok1 boolean;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a32@test.dev', '{"username":"lk_adm"}'::jsonb), (b, 'b32@test.dev', '{"username":"lk_usr"}'::jsonb);
    update public.profiles set role = 'admin' where id = a;
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category) values ('t', 'b', 'sightseeing') returning id into p;
    perform set_config('request.jwt.claims', cb, true);
    insert into public.post_likes (post_id) values (p);
    begin perform * from public.admin_list_users('', 30, 0, 'recent'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r32 values (default, '일반 회원은 회원 목록 호출 불가', ok1);
    perform set_config('request.jwt.claims', ca, true);
    insert into _r32 values (default, '관리자: 좋아요 누른 회원은 like_count 1', (select like_count = 1 from public.admin_list_users('lk_usr', 30, 0, 'recent') limit 1));
    insert into _r32 values (default, '관리자: 좋아요 안 누른 회원은 0', (select like_count = 0 from public.admin_list_users('lk_adm', 30, 0, 'recent') limit 1));
    reset role;
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r32 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r32
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r32 order by 1;
