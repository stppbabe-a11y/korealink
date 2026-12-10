-- =====================================================================
-- security_check_020.sql | 020(모임 후기/사진) 점검. 임시 회원을 만들었다가 자동 정리합니다. 마지막 줄 SUMMARY 가 PASS 면 정상.
-- =====================================================================
create temp table if not exists _r20 (n serial, test text, ok boolean);
truncate _r20;
grant all on _r20 to public;
grant usage, select on sequence _r20_n_seq to public;
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid(); g uuid := gen_random_uuid();
  m1 uuid; m2 uuid; r1 uuid; ok1 boolean; cnt int; msg text;
  ca text := json_build_object('sub', a, 'role', 'authenticated')::text;   -- a = 방장
  cb text := json_build_object('sub', b, 'role', 'authenticated')::text;   -- b = 참여 확정 회원
  cc text := json_build_object('sub', c, 'role', 'authenticated')::text;   -- c = 참여 안 한 회원(공격자)
  cg text := json_build_object('sub', g, 'role', 'authenticated', 'is_anonymous', true)::text;
  img_b1 text; img_b2 text;
begin
  begin
    insert into auth.users (id, email, raw_user_meta_data) values
      (a, 'a20@test.dev', '{"username":"rv_host"}'::jsonb), (b, 'b20@test.dev', '{"username":"rv_mem"}'::jsonb), (c, 'c20@test.dev', '{"username":"rv_out"}'::jsonb);
    insert into auth.users (id, email, raw_user_meta_data, is_anonymous) values (g, null, '{"username":"x"}'::jsonb, true);
    img_b1 := b::text || '/n' || repeat('a', 32) || '.webp';
    img_b2 := b::text || '/n' || repeat('b', 32) || '.webp';

    -- 모임 2개 (a 방장), b 가 m1 에 참여
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    insert into public.meetups (title, description, category, starts_at, place_name, lat, lng, capacity)
      values ('Review test meetup', 'Meetup for review checks.', 'food', now() + interval '2 days', 'Somewhere', 35.15, 129.12, 5) returning id into m1;
    insert into public.meetups (title, description, category, starts_at, place_name, lat, lng, capacity)
      values ('Future meetup', 'Not started yet.', 'food', now() + interval '3 days', 'Somewhere', 35.15, 129.12, 5) returning id into m2;
    reset role;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    insert into public.meetup_members (meetup_id) values (m1);
    reset role;

    -- 아직 시작 전: 후기 불가
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'too early'); ok1 := false; exception when others then ok1 := sqlerrm like '%review_not_yet%'; end;
    insert into _r20 values (default, '모임 시작 전에는 후기를 쓸 수 없다', ok1);
    reset role;

    -- 시간을 "모임 시작 1시간 후"로 돌림 (테스트 전용: 규칙 트리거를 잠시 끔)
    set session_replication_role = replica;
    update public.meetups set starts_at = now() - interval '1 hour' where id = m1;
    set session_replication_role = origin;

    -- 참여 안 한 회원 / 게스트
    perform set_config('request.jwt.claims', cc, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'I was not there'); ok1 := false; exception when others then ok1 := sqlerrm like '%review_not_member%'; end;
    insert into _r20 values (default, '참여하지 않은 회원은 후기를 쓸 수 없다', ok1);
    reset role;
    perform set_config('request.jwt.claims', cg, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'guest review'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r20 values (default, '게스트는 후기를 쓸 수 없다', ok1);
    reset role;

    -- 참여 확정 회원(b): 정상 작성 + 규칙 위반들
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body, images) values (m1, 'Great time!', array[img_b1, img_b2]) returning id into r1; ok1 := true; exception when others then ok1 := false; end;
    insert into _r20 values (default, '참여 확정 회원은 모임 후 후기+사진(2장)을 쓸 수 있다', ok1);
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'second one'); ok1 := false; exception when unique_violation then ok1 := true; when others then ok1 := false; end;
    insert into _r20 values (default, '한 모임에 후기는 1개만 쓸 수 있다', ok1);
    reset role;
    delete from public.meetup_reviews where id = r1;

    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body, images) values (m1, 'x', array[c::text || '/n' || repeat('a', 32) || '.webp']); ok1 := false; exception when others then ok1 := sqlerrm like '%bad_image_path%'; end;
    insert into _r20 values (default, '남의 폴더 사진 경로는 거절한다', ok1);
    begin insert into public.meetup_reviews (meetup_id, body, images) values (m1, 'x', array['https://evil.example/a.png']); ok1 := false; exception when others then ok1 := sqlerrm like '%bad_image_path%'; end;
    insert into _r20 values (default, '외부 주소 사진은 거절한다', ok1);
    begin insert into public.meetup_reviews (meetup_id, body, images) values (m1, 'x', array[img_b1, img_b2, b::text || '/n' || repeat('c', 32) || '.webp', b::text || '/n' || repeat('d', 32) || '.webp']); ok1 := false; exception when others then ok1 := true; end;
    insert into _r20 values (default, '사진은 최대 3장', ok1);
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, repeat('a', 501)); ok1 := false; exception when others then ok1 := true; end;
    insert into _r20 values (default, '후기 글은 500자까지', ok1);
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, '   '); ok1 := false; exception when others then ok1 := true; end;
    insert into _r20 values (default, '빈 후기(공백만)는 거절한다', ok1);
    begin insert into public.meetup_reviews (meetup_id, author_id, body) values (m1, c, 'as someone else'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r20 values (default, '남의 이름으로 후기를 쓸 수 없다', ok1);
    insert into public.meetup_reviews (meetup_id, body, images) values (m1, 'Great time!', array[img_b1]) returning id into r1;
    reset role;

    -- 읽기: 로그인 안 한 사람도 읽을 수 있음
    perform set_config('request.jwt.claims', '{}', true); set local role anon;
    select count(*) into cnt from public.meetup_reviews where meetup_id = m1;
    insert into _r20 values (default, '로그인 안 한 방문자도 후기를 읽을 수 있다', cnt = 1);
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'anon'); ok1 := false; exception when others then ok1 := true; end;
    insert into _r20 values (default, '방문자는 후기를 쓸 수 없다', ok1);
    reset role;

    -- 공격: 남의 후기 수정/삭제
    perform set_config('request.jwt.claims', cc, true); set local role authenticated;
    begin update public.meetup_reviews set body = 'hacked' where id = r1; get diagnostics cnt = row_count; exception when others then cnt := 0; end;
    insert into _r20 values (default, '남의 후기는 고칠 수 없다', cnt = 0 and exists (select 1 from public.meetup_reviews where id = r1 and body = 'Great time!'));
    delete from public.meetup_reviews where id = r1; get diagnostics cnt = row_count;
    insert into _r20 values (default, '남의 후기는 지울 수 없다', cnt = 0 and exists (select 1 from public.meetup_reviews where id = r1));
    reset role;

    -- 방장은 지울 수 있음 / 본인도 지울 수 있음
    perform set_config('request.jwt.claims', ca, true); set local role authenticated;
    delete from public.meetup_reviews where id = r1; get diagnostics cnt = row_count;
    insert into _r20 values (default, '방장은 모임 후기를 지울 수 있다', cnt = 1);
    reset role;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    insert into public.meetup_reviews (meetup_id, body) values (m1, 'again') returning id into r1;
    delete from public.meetup_reviews where id = r1; get diagnostics cnt = row_count;
    insert into _r20 values (default, '본인은 자기 후기를 지울 수 있다', cnt = 1);
    reset role;

    -- 30일 지난 모임 / 취소된 모임
    set session_replication_role = replica;
    update public.meetups set starts_at = now() - interval '31 days' where id = m1;
    set session_replication_role = origin;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'too late'); ok1 := false; exception when others then ok1 := sqlerrm like '%review_closed%'; end;
    insert into _r20 values (default, '30일이 지나면 후기를 쓸 수 없다', ok1);
    reset role;
    set session_replication_role = replica;
    update public.meetups set starts_at = now() - interval '1 hour', is_cancelled = true where id = m1;
    set session_replication_role = origin;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    begin insert into public.meetup_reviews (meetup_id, body) values (m1, 'cancelled'); ok1 := false; exception when others then ok1 := sqlerrm like '%review_closed%'; end;
    insert into _r20 values (default, '취소된 모임에는 후기를 쓸 수 없다', ok1);
    reset role;

    -- 모임이 지워지면 후기도 같이 지워짐
    set session_replication_role = replica;
    update public.meetups set is_cancelled = false where id = m1;
    set session_replication_role = origin;
    perform set_config('request.jwt.claims', cb, true); set local role authenticated;
    insert into public.meetup_reviews (meetup_id, body) values (m1, 'cascade test');
    reset role;
    delete from public.meetups where id = m1;
    insert into _r20 values (default, '모임을 지우면 후기도 함께 지워진다', not exists (select 1 from public.meetup_reviews where meetup_id = m1));

    delete from auth.users where id in (a, b, c, g);
  exception when others then
    set session_replication_role = origin;
    insert into _r20 values (default, 'ERROR: ' || sqlerrm, false);
  end;
end $$;
select n, test, case when ok then 'PASS' else 'FAIL' end as result from _r20
union all select 999, 'SUMMARY', case when bool_and(ok) and count(*) > 0 then 'PASS (' || count(*) || '/' || count(*) || ')' else 'FAIL' end from _r20
order by 1;
