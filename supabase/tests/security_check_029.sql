-- security_check_029.sql | 029(장소 좌표 변환) 점검. SUMMARY 가 PASS 면 정상.
create temp table if not exists _r29 (n serial, test text, ok boolean);
truncate _r29; grant all on _r29 to public; grant usage, select on sequence _r29_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); ok1 boolean; ca text; i int; r boolean;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a29@test.dev', '{"username":"g_a"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    begin perform count(*) from public.geocode_cache; ok1 := false; exception when others then ok1 := true; end;
    insert into _r29 values (default, '회원이 캐시 표를 직접 읽을 수 없다', ok1);
    begin insert into public.geocode_cache (key, found) values ('x', false); ok1 := false; exception when others then ok1 := true; end;
    insert into _r29 values (default, '회원이 캐시 표에 직접 쓸 수 없다', ok1);
    begin perform public.geocode_use(a, 30); ok1 := false; exception when others then ok1 := true; end;
    insert into _r29 values (default, '회원이 사용량 함수를 직접 부를 수 없다', ok1);
    reset role; set local role service_role;
    for i in 1..30 loop r := public.geocode_use(a, 30); end loop;
    insert into _r29 values (default, '30번째까지는 허용', r);
    insert into _r29 values (default, '31번째는 한도 초과로 거절', not public.geocode_use(a, 30));
    begin insert into public.geocode_cache (key, found) values ('y', true); ok1 := false; exception when others then ok1 := true; end;
    insert into _r29 values (default, '찾았다고 하면서 좌표가 없으면 거절', ok1);
    reset role;
    delete from auth.users where id = a;
  exception when others then
    insert into _r29 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r29
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r29 order by 1;
