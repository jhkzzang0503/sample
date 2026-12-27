// 서버 응답 없음 시험 (#1253) — 서버를 흉내 내(MSW) 연결이 끊긴 경우를 만든다
import { describe, expect, it } from 'vitest';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { getHome } from './home';

describe('서버에 닿지 않을 때', () => {
  it('브라우저 원문 오류 대신 「서버에 연결할 수 없습니다」 로 알린다 (#554)', async () => {
    server.use(http.get('*/api/home', () => HttpResponse.error()));
    await expect(getHome()).rejects.toThrow('서버에 연결할 수 없습니다');
  });
});
