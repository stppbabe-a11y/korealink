-- security_check_023.sql | 023(사용자 차단) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r23 (n serial, test text, ok boolean);
truncate _r23; grant all on _r23 to public; grant usage, select on sequence _r23_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); pb uuid; c1 int; ok1 boolean;
  ca text := json_build_object('sub', a, 'role', 'authenticated')::text;
  cb text := json_build_object('sub', b, 'role', 'authenticated')::text;
begin
  begin
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a23@test.dev', '{"username":"blk_a"}'::jsonb), (b, 'b23@test.dev', '{"username":"blk_b"}'::jsonb);
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    insert into public.posts (title, body) values ('B post', 'Body of B.') returning id into pb;
    reset role;

    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    select count(*) into c1 from public.posts where id = pb;
    insert into _r23 values (default, '차단 전에는 남의 글이 보인다', c1 = 1);
    perform public.block_user(b);
    select count(*) into c1 from public.posts where id = pb;
    insert into _r23 values (default, '차단하면 그 사람의 글이 목록/조회에서 사라진다', c1 = 0);
    select count(*) into c1 from public.my_blocked_users() where id = b;
    insert into _r23 values (default, '차단한 회원 목록에 나온다', c1 = 1);
    begin perform public.block_user(a); ok1 := false; exception when others then ok1 := true; end;
    insert into _r23 values (default, '자기 자신은 차단할 수 없다', ok1);
    begin insert into public.user_blocks (blocker_id, blocked_id) values (a, b); ok1 := false; exception when others then ok1 := true; end;
    insert into _r23 values (default, '표에 직접 쓰기는 막혀 있다', ok1);
    reset role;

    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    select count(*) into c1 from public.posts where id = pb;
    insert into _r23 values (default, '차단당한 사람 본인에게는 자기 글이 그대로 보인다', c1 = 1);
    select count(*) into c1 from public.user_blocks;
    insert into _r23 values (default, '다른 사람의 차단 목록은 볼 수 없다', c1 = 0);
    reset role;

    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    perform public.unblock_user(b);
    select count(*) into c1 from public.posts where id = pb;
    insert into _r23 values (default, '차단을 풀면 다시 보인다', c1 = 1);
    reset role;

    set local role anon;
    begin perform public.block_user(b); ok1 := false; exception when others then ok1 := true; end;
    insert into _r23 values (default, '로그인하지 않으면 차단 함수를 쓸 수 없다', ok1);
    reset role;
    delete from auth.users where id in (a, b);
  exception when others then
    reset role;
    insert into _r23 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r23
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r23 order by 1;
