// 표시 낱말 [--test-canary-setup:1129] — 운영 스타일에 들어가면 build.test.mjs 가 잡는다 (#1129)
// 부품 시험 준비 (#1253) — 시험에서만 쓰이고 빌드 산출물에는 들어가지 않는다.
import { afterAll, afterEach, beforeAll } from 'vitest';
import { cleanup, configure } from '@testing-library/react';
import { setupServer } from 'msw/node';

// 화면이 뜨기를 기다리는 시간(findBy · waitFor) — 기본 1초는 바쁜 PC 에서 넘는다 (#1286). 뜨면 바로 지나가 평소 시간은 그대로다.
configure({ asyncUtilTimeout: 3000 });

// 화면 코드는 `fetch('/api/…')` 처럼 상대 주소를 쓴다. Node 의 fetch 는 상대 주소를 못 읽으니 시험 주소를 앞에 붙여 준다.
const nativeFetch = globalThis.fetch;
globalThis.fetch = ((input: RequestInfo | URL, init?: RequestInit) =>
  nativeFetch(typeof input === 'string' && input.startsWith('/') ? new URL(input, window.location.origin).href : input, init)) as typeof fetch;

/** 서버 응답을 흉내 내는 곳 — 시험마다 `server.use(...)` 로 정한다. 정하지 않은 요청은 오류로 알린다. */
export const server = setupServer();
beforeAll(() => server.listen({ onUnhandledFrame: 'error' }));
afterEach(() => {
  server.resetHandlers();
  cleanup();
});
afterAll(() => server.close());
