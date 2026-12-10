-- security_check_021.sql | 021(모임 장소를 글자로만 적기) 점검. 마지막 줄 SUMMARY 가 PASS 면 정상.
create temp table if not exists _r21 (n serial, test text, ok boolean);
truncate _r21; grant all on _r21 to public; grant usage, select on sequence _r21_n_seq to public;
do $$
declare a uuid := gen_random_uuid(); m1 uuid; ok1 boolean;
  ca text := json_build_object('sub', a, 'role', 'authenticated')::text;
begin
  begin
    insert into auth.users (id, email, raw_user_meta_data) values (a, 'a21@test.dev', '{"username":"place_a"}'::jsonb);
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    begin insert into public.meetups (title, description, category, starts_at, place_name, capacity) values ('Text place', 'Meet at the exit.', 'food', now() + interval '2 days', 'Haeundae Station Exit 3, Busan', 4) returning id into m1; ok1 := true; exception when others then ok1 := false; end;
    insert into _r21 values (default, '좌표 없이 장소 글자만으로 모임을 만들 수 있다', ok1);
    begin insert into public.meetups (title, description, category, starts_at, place_name, lat, capacity) values ('Half geo', 'x', 'food', now() + interval '2 days', 'Somewhere', 35.1, 4); ok1 := false; exception when others then ok1 := true; end;
    insert into _r21 values (default, '위도만 있고 경도가 없으면 거절한다', ok1);
    begin insert into public.meetups (title, description, category, starts_at, place_name, lat, lng, capacity) values ('Bad geo', 'x', 'food', now() + interval '2 days', 'Somewhere', 135.1, 129.0, 4); ok1 := false; exception when others then ok1 := true; end;
    insert into _r21 values (default, '범위를 벗어난 좌표는 거절한다', ok1);
    begin insert into public.meetups (title, description, category, starts_at, place_name, capacity) values ('Long place', 'x', 'food', now() + interval '2 days', repeat('가', 150), 4); ok1 := true; exception when others then ok1 := false; end;
    insert into _r21 values (default, '장소 글자는 150자까지 가능하다', ok1);
    begin insert into public.meetups (title, description, category, starts_at, place_name, capacity) values ('Too long place', 'x', 'food', now() + interval '2 days', repeat('가', 151), 4); ok1 := false; exception when others then ok1 := true; end;
    insert into _r21 values (default, '장소 글자가 151자 이상이면 거절한다', ok1);
    begin insert into public.meetups (title, description, category, starts_at, place_name, capacity) values ('Blank place', 'x', 'food', now() + interval '2 days', '   ', 4); ok1 := false; exception when others then ok1 := true; end;
    insert into _r21 values (default, '빈 장소(공백만)는 거절한다', ok1);
    reset role;
    delete from auth.users where id = a;
  exception when others then
    insert into _r21 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r21
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r21 order by 1;
