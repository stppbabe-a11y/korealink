-- security_check_022.sql | 022(글 장소를 글자로만 적기) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r22 (n serial, test text, ok boolean);
truncate _r22; grant all on _r22 to public; grant usage, select on sequence _r22_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); ok1 boolean;
  ca text := json_build_object('sub', a, 'role', 'authenticated')::text;
begin
  begin
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a22@test.dev', '{"username":"postplace_a"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    begin insert into public.posts (title, body, place_name) values ('Text place', 'Body text here.', 'Haeundae Beach, Busan'); ok1 := true; exception when others then ok1 := false; end;
    insert into _r22 values (default, '좌표 없이 장소 글자만으로 글을 쓸 수 있다', ok1);
    begin insert into public.posts (title, body) values ('No place', 'Body text here.'); ok1 := true; exception when others then ok1 := false; end;
    insert into _r22 values (default, '장소 없이도 글을 쓸 수 있다', ok1);
    begin insert into public.posts (title, body, place_name, lat) values ('Half geo', 'x', 'Somewhere', 35.1); ok1 := false; exception when others then ok1 := true; end;
    insert into _r22 values (default, '위도만 있고 경도가 없으면 거절한다', ok1);
    begin insert into public.posts (title, body, place_name, lat, lng) values ('Bad geo', 'x', 'Somewhere', 135.1, 129.0); ok1 := false; exception when others then ok1 := true; end;
    insert into _r22 values (default, '범위를 벗어난 좌표는 거절한다', ok1);
    begin insert into public.posts (title, body, place_name) values ('Long place', 'x', repeat('가', 150)); ok1 := true; exception when others then ok1 := false; end;
    insert into _r22 values (default, '장소 글자는 150자까지 가능하다', ok1);
    begin insert into public.posts (title, body, place_name) values ('Too long place', 'x', repeat('가', 151)); ok1 := false; exception when others then ok1 := true; end;
    insert into _r22 values (default, '장소 글자가 151자 이상이면 거절한다', ok1);
    begin insert into public.posts (title, body, place_name) values ('Blank place', 'x', '   '); ok1 := false; exception when others then ok1 := true; end;
    insert into _r22 values (default, '빈 장소(공백만)는 거절한다', ok1);
    reset role;
    delete from auth.users where id = a;
  exception when others then
    insert into _r22 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r22
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r22 order by 1;
