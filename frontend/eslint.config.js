// ESLint (#1253) — 흔한 실수만 잡는다. 타입 정보를 읽는 무거운 규칙 · react-hooks 의 recommended 묶음 · jsx-a11y 는 쓰지 않는다.
// 접근성은 화면 자동 시험의 axe 가 맡는다(`E2E_ONLY=접근성 npm run e2e`).
import js from '@eslint/js';
import tseslint from 'typescript-eslint';
import reactHooks from 'eslint-plugin-react-hooks';

export default tseslint.config(
  // e2e 는 브라우저를 띄우는 Node 스크립트(.mjs)라 브라우저용 글로벌 · 규칙이 맞지 않는다 — 화면 코드(src)만 검사한다
  { ignores: ['dist', 'node_modules', 'e2e'] },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    files: ['**/*.{ts,tsx}'],
    plugins: { 'react-hooks': reactHooks },
    rules: {
      'react-hooks/rules-of-hooks': 'error',
      'react-hooks/exhaustive-deps': 'error',
    },
    // 검사를 끈 주석이 더는 필요 없으면 알린다 (기본값은 경고라 명령이 실패하지 않는다)
    linterOptions: { reportUnusedDisableDirectives: 'error' },
  },
);
