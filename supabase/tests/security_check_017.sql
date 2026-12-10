-- security_check_017.sql | 017(번역 캐시) 점검: 일반 회원/비회원이 번역 표를 읽거나 쓸 수 없는지. 마지막 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r17 (n serial, test text, ok boolean);
truncate _r17;
grant all on _r17 to public;
grant usage, select on sequence _r17_n_seq to public;
do $$
declare u uuid := gen_random_uuid(); cu text := json_build_object('sub', u, 'role', 'authenticated')::text; ok1 boolean;
begin
  insert into public.translations (kind, ref_id, lang, src_hash, body) values ('post', gen_random_uuid(), 'en', 'h', 'hello');
  perform set_config('request.jwt.claims', cu, true); set local role authenticated;
  begin perform 1 from public.translations limit 1; ok1 := false; exception when insufficient_privilege then ok1 := true; end;
  insert into _r17 values (default, '로그인 회원은 번역 표를 읽을 수 없다', ok1);
  begin insert into public.translations (kind, ref_id, lang, src_hash, body) values ('post', gen_random_uuid(), 'ko', 'h', 'x'); ok1 := false; exception when insufficient_privilege then ok1 := true; end;
  insert into _r17 values (default, '로그인 회원은 번역을 직접 저장할 수 없다', ok1);
  begin perform public.translate_use(u, 5); ok1 := false; exception when insufficient_privilege then ok1 := true; end;
  insert into _r17 values (default, '로그인 회원은 사용량 함수를 직접 부를 수 없다', ok1);
  reset role;
  set local role anon;
  begin perform 1 from public.translations limit 1; ok1 := false; exception when insufficient_privilege then ok1 := true; end;
  insert into _r17 values (default, '비회원도 번역 표를 읽을 수 없다', ok1);
  reset role;
  insert into _r17 values (default, '서버(service_role 권한)는 사용량을 올리고 한도를 지킨다', (select public.translate_use(u, 2)) and (select public.translate_use(u, 2)) and not (select public.translate_use(u, 2)));
  delete from public.translations; delete from public.translate_usage;
end $$;
select test, case when ok then 'PASS' else 'FAIL' end as result from _r17 order by n;
select case when bool_and(ok) then 'SUMMARY: PASS' else 'SUMMARY: FAIL' end from _r17;
