-- 영어/다른 언어 여행 팁 행사의 홈페이지를 다시 알아보게 하는 한 번짜리 SQL
-- (영문 데이터에서 '홈페이지 없음'으로 저장된 행사를 '아직 모름'으로 되돌립니다. 데이터를 지우지 않습니다.)
update public.kto_events set homepage = null where lang = 'en' and homepage = '';
select count(*) as rows_to_retry from public.kto_events where lang = 'en' and homepage is null;
