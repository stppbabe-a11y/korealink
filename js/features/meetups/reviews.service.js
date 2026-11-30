// reviews.service.js | 모임 후기 + 사진 (모임 시작 시각이 지난 뒤)
//   규칙(참여자만/시작 후/30일 이내/후기 1개/사진 3장/경로 검사)은 모두 서버(020_meetup_reviews.sql)가 강제합니다.
//   사진은 작게 줄여서(후기용: 960px·약 150KB, 목록용 320px·약 30KB) 저장공간 비용을 아낍니다.
import { sb } from '../../core/supabase.js';
import { PHOTO_REVIEW } from '../../core/utils.js';
import { uploadImages, removeImages } from '../posts/posts.service.js';

export const REVIEW_MAX_PHOTOS = 3;
export const REVIEW_MAX_CHARS = 500;
const AUTHOR = 'author:profiles!meetup_reviews_author_id_fkey(id,username,display_name,avatar_path,country)';
const COLS = `id,meetup_id,author_id,body,images,created_at,${AUTHOR}`;

export async function listReviews(meetupId) {
  const { data, error } = await sb.from('meetup_reviews').select(COLS).eq('meetup_id', meetupId)
    .order('created_at', { ascending: false }).limit(40);
  if (error) throw error;
  return data ?? [];
}

export async function createReview(meetupId, body, files) {
  const images = files.length ? await uploadImages(files, PHOTO_REVIEW) : [];
  const { data, error } = await sb.from('meetup_reviews').insert({ meetup_id: meetupId, body, images }).select(COLS).single();
  if (error) { await removeImages(images); throw error; }      // 저장 실패하면 올린 사진도 바로 정리
  return data;
}

// 지우기: 본인 사진은 저장소에서도 같이 지웁니다 (방장/관리자가 지운 경우 남의 사진 파일은 서버 규칙상 못 지움)
export async function deleteReview(review, mine) {
  const { error } = await sb.from('meetup_reviews').delete().eq('id', review.id);
  if (error) throw error;
  if (mine) await removeImages(review.images ?? []);
}
