-- 030 점검: 허용값 추가만 했고 RLS/권한은 그대로인지
do $$ declare r text; begin
  if not exists (select 1 from pg_constraint where conname='posts_category_chk' and pg_get_constraintdef(oid) like '%tip_qna%') then raise exception 'FAIL: tip categories missing'; end if;
  if not (select relrowsecurity from pg_class where oid='public.posts'::regclass) then raise exception 'FAIL: posts RLS off'; end if;
  raise notice 'SUMMARY PASS 030';
end $$;
