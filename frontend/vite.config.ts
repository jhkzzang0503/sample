import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { fileURLToPath, URL } from 'node:url';
import { visualizer } from 'rollup-plugin-visualizer';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

// public/ 의 theme.js 는 파일 이름이 바뀌지 않는다 — 내용이 바뀌면 주소(?v=)가 바뀌게 해 옛것이 남지 않게 한다 (#1129)
const themeVersion = () => ({
  name: 'theme-version',
  transformIndexHtml(html: string) {
    const hash = createHash('sha256')
      .update(readFileSync(new URL('./public/theme.js', import.meta.url)))
      .digest('hex')
      .slice(0, 8);
    return html.replace('src="/theme.js"', `src="/theme.js?v=${hash}"`);
  },
});

// `npm run analyze`(--mode analyze)일 때만 빌드 크기 그림(dist 밖 stats.html)을 만든다 — 보통 빌드에는 영향이 없다 (#1253)
export default defineConfig(({ mode }) => ({
  plugins: [react(), tailwindcss(), themeVersion(), ...(mode === 'analyze' ? [visualizer({ filename: 'stats.html', gzipSize: true })] : [])],
  resolve: {
    alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
  },
  // 화면 자동 시험(`npm run e2e`)이 포트 · 백엔드 주소를 환경변수로 바꾼다 — 없으면 지금 값 (#1242)
  server: {
    port: Number(process.env.E2E_FRONT_PORT) || 5173,
    proxy: { '/api': process.env.E2E_BACKEND_URL || 'http://localhost:8080' },
  },
}));
