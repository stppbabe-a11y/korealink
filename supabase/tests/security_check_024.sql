-- security_check_024.sql | 024(인기 검색어) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r24 (n serial, test text, ok boolean);
truncate _r24; grant all on _r24 to public; grant usage, select on sequence _r24_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c1 int; ok1 boolean;
  ca text := json_build_object('sub', a, 'role', 'authenticated')::text;
  cb text := json_build_object('sub', b, 'role', 'authenticated')::text;
begin
  begin
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a24@test.dev', '{"username":"srch_a"}'::jsonb), (b, 'b24@test.dev', '{"username":"srch_b"}'::jsonb);

    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    perform public.log_search('Seoul Food');
    perform public.log_search('seoul food');      -- 같은 단어 같은 날 → 한 번만
    perform public.log_search('solo term');       -- 혼자만 검색한 단어
    perform public.log_search('x');               -- 너무 짧음 → 무시
    begin select count(*) into c1 from public.search_log; ok1 := false; exception when others then ok1 := true; end;
    insert into _r24 values (default, '기록 표를 직접 읽을 수 없다', ok1);
    begin insert into public.search_log (user_id, term) values (a, 'hack'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r24 values (default, '기록 표에 직접 쓸 수 없다', ok1);
    reset role;

    select count(*) into c1 from public.search_log where user_id = a;
    insert into _r24 values (default, '같은 단어는 하루 1번, 너무 짧은 단어는 기록 안 됨 (2개만 남음)', c1 = 2);

    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    perform public.log_search('  SEOUL   food ');   -- 공백/대소문자 정리되어 같은 단어
    select count(*) into c1 from public.popular_searches() where term = 'seoul food' and searchers = 2;
    insert into _r24 values (default, '서로 다른 회원 2명이 검색하면 인기 검색어에 나온다', c1 = 1);
    select count(*) into c1 from public.popular_searches() where term = 'solo term';
    insert into _r24 values (default, '혼자 검색한 단어는 나오지 않는다', c1 = 0);
    reset role;

    set local role anon;
    select count(*) into c1 from public.popular_searches();
    insert into _r24 values (default, '로그인 안 해도 인기 검색어는 볼 수 있다', c1 >= 1);
    begin perform public.log_search('anon term'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r24 values (default, '로그인하지 않으면 검색어를 기록할 수 없다', ok1);
    reset role;

    delete from auth.users where id in (a, b);
    select count(*) into c1 from public.search_log where user_id in (a, b);
    insert into _r24 values (default, '회원이 삭제되면 검색 기록도 함께 삭제된다', c1 = 0);
  exception when others then
    reset role;
    insert into _r24 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r24
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r24 order by 1;
