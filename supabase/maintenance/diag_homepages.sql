-- 점검용 (읽기만 합니다. 데이터를 바꾸지 않습니다)
-- 1) 언어별 홈페이지 상태: 주소있음 / 없음('') / 아직모름(null)
select lang,
       count(*) as total,
       count(*) filter (where homepage like 'http%') as has_url,
       count(*) filter (where homepage = '') as empty,
       count(*) filter (where homepage is null) as unknown
from public.kto_events group by lang order by lang;

-- 2) 영문 행사 중 '같은 날짜 + 300m 안'의 한국어 행사가 있는 것과, 그 한국어 행사에 홈페이지가 있는 것
select count(*) as en_events,
       count(*) filter (where exists (select 1 from public.kto_events k where k.lang='ko' and k.start_date=e.start_date and coalesce(k.end_date,k.start_date)=coalesce(e.end_date,e.start_date) and abs(k.lat-e.lat)<0.003 and abs(k.lng-e.lng)<0.003)) as has_ko_match,
       count(*) filter (where exists (select 1 from public.kto_events k where k.lang='ko' and k.start_date=e.start_date and coalesce(k.end_date,k.start_date)=coalesce(e.end_date,e.start_date) and abs(k.lat-e.lat)<0.003 and abs(k.lng-e.lng)<0.003 and k.homepage like 'http%')) as ko_match_with_url
from public.kto_events e where e.lang='en';

-- 3) 영문 행사 5개 샘플
select id, title, start_date, end_date, lat, lng, homepage from public.kto_events where lang='en' order by start_date limit 5;
