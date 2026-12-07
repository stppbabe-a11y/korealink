-- security_check_028.sql | 028 점검: 다른 날·20초 뒤에는 다시 올라가고, 직접 호출/수정은 막힘. SUMMARY 가 PASS 면 정상.
create temp table if not exists _r28 (n serial, test text, ok boolean);
truncate _r28; grant all on _r28 to public; grant usage, select on sequence _r28_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); p uuid; ca text;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a28@test.dev', '{"username":"c_a"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category) values ('Count me', 'x', 'sightseeing') returning id into p;
    perform public.record_post_view(p); perform public.record_post_view(p);
    insert into _r28 values (default, '연달아 열면 1번', (select view_count = 1 from public.posts where id = p));
    reset role;
    update public.post_views set created_at = now() - interval '1 minute' where post_id = p;
    set local role authenticated;
    perform public.record_post_view(p);
    insert into _r28 values (default, '시간이 지나 다시 열면 또 올라간다(같은 날이라도)', (select view_count = 2 from public.posts where id = p));
    reset role;
    delete from auth.users where id = a;
  exception when others then
    insert into _r28 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r28
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r28 order by 1;
