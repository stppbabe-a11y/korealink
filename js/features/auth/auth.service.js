// auth.service.js | 회원가입 / 로그인 / 로그아웃 / 세션 관리 (서버와 대화하는 부분만)
//
// 비밀번호는 이 앱 코드 어디에도 저장되지 않습니다.
// 입력된 비밀번호는 암호화된 연결(HTTPS)로 Supabase Auth 에 전달되고,
// 서버에서 bcrypt 로 "해시"(되돌릴 수 없는 형태)되어 저장됩니다.
import { sb } from '../../core/supabase.js';
import { state, emit, isLoggedIn } from '../../core/store.js';
import { getLang, setLang } from '../../core/i18n.js';
import { navigate } from '../../core/router.js';

export const USERNAME_RE = /^[A-Za-z0-9_]{3,20}$/;

// 현재 주소에서 앱 시작 주소만 만들기 (이메일 링크가 돌아올 곳)
const appUrl = () => location.origin + location.pathname;

export async function signInWithGoogle() {
  const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: appUrl() } });
  if (error) throw error;
}

export async function signInWithKakao() {
  const { error } = await sb.auth.signInWithOAuth({ provider: 'kakao', options: { redirectTo: appUrl() } });
  if (error) throw error;
}

// 게스트로 입장: 이메일/비밀번호 없이 임시 계정이 만들어져 "채팅 글자 메시지"만 쓸 수 있습니다.
//   (Supabase 대시보드에서 Anonymous sign-ins 를 켜야 동작. 글/모임/사진 올리기는 서버 규칙이 막음)
export async function signInAsGuest() {
  const { error } = await sb.auth.signInAnonymously();
  if (error) throw error;
  await loadMyProfile().catch(() => {});
  emit('auth');
}

export async function signOut() {
  await sb.auth.signOut();
}

export async function loadMyProfile() {
  const { data, error } = await sb.rpc('my_profile');          // 내 프로필 + 비공개 설정값(본인만 볼 수 있는 금고) 함께
  if (!error) {
    state.profile = Array.isArray(data) ? (data[0] ?? null) : (data ?? null);
    if (state.profile) return state.profile;
  }
  // 안전장치: my_profile 을 못 쓰는 경우(006 미적용 등)에도 로그인/채팅이 막히지 않도록 공개 프로필만이라도 불러옴
  console.warn('[auth] my_profile failed, falling back', error);
  const uid = state.session?.user?.id;
  const { data: pub, error: e2 } = await sb.from('profiles').select('id,username,display_name,avatar_path,bio,country,language,role,is_banned,created_at').eq('id', uid).maybeSingle();
  if (e2) throw e2;
  state.profile = pub ?? null;
  return state.profile;
}

// ---- 앱 시작 시 한 번 호출: 로그인 상태를 계속 지켜봄 ---------------------------
// 서버 응답이 늦거나 멈춰도 앱이 시작 화면에서 멈추지 않도록 시간 제한을 둡니다 (제한 시간이 지나면 로그아웃 상태로 먼저 열림)
const withTimeout = (promise, ms) => Promise.race([promise, new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), ms))]);

// 최종 방문 기록: 로그인 회원이 앱을 열거나 다시 돌아오면 서버에 알림 (5분에 한 번만, 실패해도 무시 — SQL 031 전이면 조용히 건너뜀)
let lastSeenSent = 0;
function touchSeen() {
  if (!isLoggedIn() || document.hidden || Date.now() - lastSeenSent < 5 * 60 * 1000) return;
  lastSeenSent = Date.now();
  Promise.resolve(sb.rpc('touch_last_seen')).catch(() => {});
}

export async function initAuth() {
  let session = null;
  try { session = (await withTimeout(sb.auth.getSession(), 4000)).data.session; } catch (e) { console.error('[auth] getSession failed', e); }
  state.session = session;
  if (state.session) {
    try { await withTimeout(loadMyProfile(), 4000); } catch (e) { console.error('[auth] profile load failed', e); }
    if (!state.profile) {
      // 삭제된 계정 등으로 프로필이 없으면 폰에 남은 옛 로그인 기록을 지워 깨끗하게 시작
      state.session = null;
      sb.auth.signOut({ scope: 'local' }).catch(() => {});
    }
    if (state.profile?.language && isLoggedIn()) setLang(state.profile.language, { persist: true });
  }
  state.ready = true;
  touchSeen();
  document.addEventListener('visibilitychange', touchSeen);

  sb.auth.onAuthStateChange((event, session) => {
    const wasUser = state.session?.user?.id;
    state.session = session;
    if (event === 'TOKEN_REFRESHED') return;           // 조용한 갱신 — 화면은 그대로
    // 사진 고르기/앱 전환 후 돌아오면 같은 사람으로 SIGNED_IN 이 또 오는데, 이때 화면을 다시 그리면 쓰던 글이 지워집니다.
    if ((event === 'SIGNED_IN' || event === 'INITIAL_SESSION' || event === 'USER_UPDATED') && session && wasUser === session.user.id && state.profile) return;
    // ※ 이 콜백 안에서 sb 를 직접 await 하면 교착(멈춤)될 수 있어 setTimeout 으로 한 박자 늦춥니다.
    setTimeout(async () => {
      if (!session) {
        state.profile = null;
      } else if (wasUser !== session.user.id || !state.profile) {
        try { await loadMyProfile(); } catch (e) { console.error('[auth] profile load failed', e); }
        if (state.profile?.language && isLoggedIn()) setLang(state.profile.language);
      }
      emit('auth');
      touchSeen();
    }, 0);
  });
}
