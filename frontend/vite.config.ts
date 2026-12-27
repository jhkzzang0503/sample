import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { fileURLToPath, URL } from 'node:url';
import { visualizer } from 'rollup-plugin-visualizer';

// `npm run analyze`(--mode analyze)일 때만 빌드 크기 그림(dist 밖 stats.html)을 만든다 — 보통 빌드에는 영향이 없다 (#1253)
export default defineConfig(({ mode }) => ({
  plugins: [react(), tailwindcss(), ...(mode === 'analyze' ? [visualizer({ filename: 'stats.html', gzipSize: true })] : [])],
  resolve: {
    alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
  },
  // 화면 자동 시험(`npm run e2e`)이 포트 · 백엔드 주소를 환경변수로 바꾼다 — 없으면 지금 값 (#1242)
  server: {
    port: Number(process.env.E2E_FRONT_PORT) || 5173,
    proxy: { '/api': process.env.E2E_BACKEND_URL || 'http://localhost:8080' },
  },
}));
