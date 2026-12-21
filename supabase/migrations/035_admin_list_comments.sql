-- =====================================================================
-- 035_admin_list_comments.sql | 관리자 "댓글" 탭: 모든 글의 모든 댓글(숨김 포함)을 최신순으로 조회
--   * 관리자만 호출 가능(함수 첫 줄에서 서버가 is_admin() 확인). 여러 번 실행해도 안전합니다.
--   * 숨김/삭제는 기존 admin_set_hidden / comments 삭제 정책(관리자 허용)을 그대로 사용합니다.
-- =====================================================================
create or replace function public.admin_list_comments(p_query text default '', p_limit integer default 30, p_offset integer default 0)
returns table (id uuid, post_id uuid, post_title text, parent_id uuid, author_id uuid, username text, display_name text,
               body text, like_count integer, is_hidden boolean, created_at timestamptz, total bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare q text := '%' || replace(replace(replace(btrim(coalesce(p_query, '')), '\', '\\'), '%', '\%'), '_', '\_') || '%';
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
    select c.id, c.post_id, po.title, c.parent_id, c.author_id, pr.username, pr.display_name,
           c.body, c.like_count, c.is_hidden, c.created_at, count(*) over ()
    from public.comments c
    left join public.posts po on po.id = c.post_id
    left join public.profiles pr on pr.id = c.author_id
    where btrim(coalesce(p_query, '')) = '' or c.body ilike q or pr.username ilike q or pr.display_name ilike q or po.title ilike q
    order by c.created_at desc
    limit least(greatest(coalesce(p_limit, 30), 1), 100) offset greatest(coalesce(p_offset, 0), 0);
end;
$$;
revoke all on function public.admin_list_comments(text, integer, integer) from public, anon, authenticated;
grant execute on function public.admin_list_comments(text, integer, integer) to authenticated;
