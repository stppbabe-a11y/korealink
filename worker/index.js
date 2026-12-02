// worker/index.js | Cloudflare Workers 진입점 (아주 작음)
// 하는 일은 단 하나: 구글 플레이 앱 인증 파일 /.well-known/assetlinks.json 을 직접 응답합니다.
//   (점(.)으로 시작하는 폴더는 정적 파일 호스팅에서 빠질 수 있어서, 코드로 내보내면 항상 안전합니다)
// 내용은 저장소의 well-known/assetlinks.json 하나만 고치면 됩니다. 그 외 모든 주소는 기존처럼 정적 파일(deploy 폴더)이 응답합니다.
import assetlinks from '../well-known/assetlinks.json';

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === '/.well-known/assetlinks.json') {
      return new Response(JSON.stringify(assetlinks, null, 2) + '\n', {
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'public, max-age=300',
          'x-content-type-options': 'nosniff',
        },
      });
    }
    return env.ASSETS.fetch(request);
  },
};
