-- 017_translations.sql | 번역 버튼용: 번역 결과 저장(캐시) + 하루 사용량 제한
--   · 번역은 서버(Edge Function "translate")만 합니다. 앱(브라우저)은 이 표를 직접 읽거나 쓸 수 없습니다. (RLS 켬 + 권한 없음)
--   · 같은 글을 같은 언어로 두 번 번역하지 않도록 결과를 저장합니다. 원문이 바뀌면(src_hash 다름) 다시 번역합니다.
create table if not exists public.translations (
  kind       text not null,
  ref_id     uuid not null,
  lang       text not null,
  src_hash   text not null,
  title      text,
  body       text not null,
  created_at timestamptz not null default now(),
  primary key (kind, ref_id, lang),
  constraint translations_kind_chk check (kind in ('post', 'comment', 'meetup')),
  constraint translations_lang_chk check (lang in ('en','ko','ja','zh','zh-TW','es','fr','de','ru','vi','th','id')),
  constraint translations_len_chk check (char_length(body) <= 12000 and (title is null or char_length(title) <= 600))
);
alter table public.translations enable row level security;
revoke all on public.translations from anon, authenticated;

create table if not exists public.translate_usage (
  user_id uuid not null,
  day     date not null default (now() at time zone 'utc')::date,
  n       integer not null default 0,
  primary key (user_id, day)
);
alter table public.translate_usage enable row level security;
revoke all on public.translate_usage from anon, authenticated;

-- 하루 번역 횟수 올리기 (서버 전용). 한도를 넘으면 false.  p_limit 은 서버 함수가 정합니다.
create or replace function public.translate_use(p_user uuid, p_limit int)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v int;
begin
  insert into public.translate_usage (user_id, day, n) values (p_user, (now() at time zone 'utc')::date, 1)
  on conflict (user_id, day) do update set n = public.translate_usage.n + 1 returning n into v;
  return v <= p_limit;
end $$;
revoke all on function public.translate_use(uuid, int) from public, anon, authenticated;
grant execute on function public.translate_use(uuid, int) to service_role;

-- 오래된 사용량 기록 정리용(선택): 14일 지난 것 삭제
create or replace function public.translate_cleanup() returns void language sql security definer set search_path = '' as $$
  delete from public.translate_usage where day < (now() at time zone 'utc')::date - 14;
$$;
revoke all on function public.translate_cleanup() from public, anon, authenticated;
grant execute on function public.translate_cleanup() to service_role;
