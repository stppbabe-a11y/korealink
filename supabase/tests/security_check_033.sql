-- security_check_033.sql | 033(관리자 회원 정렬) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r33 (n serial, test text, ok boolean);
truncate _r33; grant all on _r33 to public; grant usage, select on sequence _r33_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); ca text; cb text; p uuid; ok1 boolean;
begin
  begin
    ca := json_build_object('sub', a, 'role', 'authenticated')::text; cb := json_build_object('sub', b, 'role', 'authenticated')::text;
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a33@test.dev', '{"username":"st_adm"}'::jsonb), (b, 'b33@test.dev', '{"username":"st_usr"}'::jsonb);
    update public.profiles set role = 'admin' where id = a;
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.posts (title, body, category) values ('t', 'b', 'sightseeing') returning id into p;
    perform set_config('request.jwt.claims', cb, true);
    insert into public.post_likes (post_id) values (p);
    begin perform * from public.admin_list_users('', 30, 0, 'recent'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r33 values (default, '일반 회원은 회원 목록 호출 불가', ok1);
    perform set_config('request.jwt.claims', ca, true);
    insert into _r33 values (default, '관리자: 마지막 글 시각·포인트 열', (select last_post_at is not null and points = 0 from public.admin_list_users('st_adm', 30, 0, 'recent') limit 1));
    insert into _r33 values (default, '정렬 posts: 글 쓴 회원이 맨 앞', (select username = 'st_adm' from public.admin_list_users('st_', 30, 0, 'posts') limit 1));
    insert into _r33 values (default, '정렬 likes: 좋아요 누른 회원이 맨 앞', (select username = 'st_usr' from public.admin_list_users('st_', 30, 0, 'likes') limit 1));
    insert into _r33 values (default, '정렬 last_post: 글 쓴 회원이 맨 앞', (select username = 'st_adm' from public.admin_list_users('st_', 30, 0, 'last_post') limit 1));
    insert into _r33 values (default, '정렬 new/old 는 서로 반대', (select (select username from public.admin_list_users('st_', 30, 0, 'new') limit 1) <> (select username from public.admin_list_users('st_', 30, 0, 'old') limit 1)));
    insert into _r33 values (default, '정렬 points/모르는 값도 오류 없이 동작', (select count(*) = 2 from public.admin_list_users('st_', 30, 0, 'points')) and (select count(*) = 2 from public.admin_list_users('st_', 30, 0, 'zzz')));
    reset role;
    delete from auth.users where id in (a, b);
  exception when others then
    insert into _r33 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r33
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r33 order by 1;
