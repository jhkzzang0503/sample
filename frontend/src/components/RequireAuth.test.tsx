// 로그인 화면에 무엇을 싣는가 (#1287) — 스스로 로그아웃하면 홈, 세션이 끊긴 것은 보던 곳
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { me } from '@/api';
import { AuthProvider, useAuth } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import { RequireAuth } from './RequireAuth';

function Page() {
  const { logout } = useAuth();
  return (
    <>
      <button type="button" onClick={() => void logout()}>
        나가기
      </button>
      <button type="button" onClick={() => void me().catch(() => undefined)}>
        다음 요청
      </button>
    </>
  );
}
function Login() {
  const state = useLocation().state as { from?: string } | null;
  return <p>돌아갈 곳: {state?.from ?? '없음'}</p>;
}

function show(logoutStatus = 204) {
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'kim', nickname: '김', bio: '' }), { once: true }),
    http.get('*/api/auth/me', () => new HttpResponse(null, { status: 401 })),
    http.post('*/api/auth/logout', () => new HttpResponse(null, { status: logoutStatus })),
  );
  render(
    <MemoryRouter initialEntries={['/posts/3']}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Routes>
            <Route element={<RequireAuth />}>
              <Route path="/posts/:id" element={<Page />} />
            </Route>
            <Route path="/login" element={<Login />} />
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
}

describe('로그인 화면에 싣는 주소', () => {
  it.each([204, 401])('스스로 로그아웃하면 싣지 않는다 (응답 %i)', async (status) => {
    show(status);
    fireEvent.click(await screen.findByRole('button', { name: '나가기' }));
    expect(await screen.findByText('돌아갈 곳: 없음')).toBeTruthy();
  });

  it('세션이 끊긴 것이면 보던 주소를 싣는다', async () => {
    show();
    fireEvent.click(await screen.findByRole('button', { name: '다음 요청' }));
    expect(await screen.findByText('돌아갈 곳: /posts/3')).toBeTruthy();
  });
});
