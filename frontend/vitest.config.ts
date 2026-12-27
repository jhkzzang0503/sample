// 부품 시험(`npm test`) 설정 (#1253) — 빌드 설정(vite.config.ts)을 그대로 따르고 시험 쪽만 더한다. 개발용이라 `npm run build` 산출물에는 들어가지 않는다.
import { defineConfig, mergeConfig } from 'vitest/config';
import viteConfig from './vite.config';

export default defineConfig((env) =>
  mergeConfig(
    typeof viteConfig === 'function' ? viteConfig(env) : viteConfig,
    defineConfig({
      test: {
        environment: 'jsdom',
        include: ['src/**/*.test.{ts,tsx}'],
        setupFiles: ['./src/test/setup.ts'],
      },
    }),
  ),
);
