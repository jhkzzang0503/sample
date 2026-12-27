// 읽어 주는 이름에 보이는 글이 들어 있는가 · 본문 영역 · 큰 제목 (#1354)
import { describe, expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AlertBell } from '@/components/AlertBell';
import { AuthShell } from '@/components/AuthShell';
import { HeaderSearchBox } from '@/components/HeaderSearch';
import { Layout } from '@/components/Layout';
import { RequireAuth } from '@/components/RequireAuth';
import { AlertsProvider } from '@/lib/alerts';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import HomePage from '@/pages/HomePage';
import NotFoundPage from '@/pages/NotFoundPage';

const at = (ui: React.ReactNode) =>
  render(
    <MemoryRouter>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>{ui}</AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
const unread = (n: number) =>
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'kim', nickname: '김', bio: '', admin: false })),
    http.get('*/api/alerts/count', () => HttpResponse.json({ unread: n })),
  );

describe('읽어 주는 표시', () => {
  it('홈 머리의 검색 칸', () => {
    unread(0);
    at(<HeaderSearchBox />);
    const link = screen.getByRole('link');
    // 화면에 보이는 두 토막(안내 글 · Ctrl K)이 차례로 들어 있다
    expect(link.getAttribute('aria-label')).toBe('글, 사람을 찾아보세요 Ctrl K 검색');
    expect([...link.querySelectorAll('span')].map((s) => s.textContent).join(' ')).toBe('글, 사람을 찾아보세요 Ctrl K');
  });

  it.each([
    [2, '2'],
    [100, '99+'],
  ])('알림 종 — 안 읽은 것 %i개', async (n, shown) => {
    unread(n);
    at(
      <AlertsProvider>
        <AlertBell />
      </AlertsProvider>,
    );
    const link = await screen.findByRole('link', { name: `안 읽은 알림 ${shown}` });
    expect(link.textContent).toBe(shown);
  });

  it('휴대폰 아래 메뉴의 알림', async () => {
    unread(2);
    at(<Layout />);
    const links = await screen.findAllByRole('link', { name: '안 읽은 알림 2' });
    expect(links).toHaveLength(2); // 머리의 종 · 아래 메뉴
  });

  it('홈의 글쓰기 상자', async () => {
    unread(0);
    server.use(
      http.get('*/api/home', () => HttpResponse.json({ boards: [], notice: null, week: { posts: 0, comments: 0, likes: 0 }, today: { posts: 0, comments: 0 } })),
      http.get('*/api/home/posts', () => HttpResponse.json({ sort: 'popular', posts: [] })),
    );
    at(<HomePage />);
    const link = await screen.findByRole('link', { name: /새 글 쓰기/ });
    expect(link.getAttribute('aria-label')).toContain(link.textContent);
  });

  it('로그인 · 가입 틀에는 본문 영역이 하나 있다', () => {
    unread(0);
    at(
      <AuthShell>
        <p>폼</p>
      </AuthShell>,
    );
    expect(screen.getAllByRole('main')).toHaveLength(1);
    expect(screen.getByRole('main').textContent).toBe('폼');
  });

  it('로그인 확인을 못 한 화면에도 본문 영역과 큰 제목이 있다', async () => {
    server.use(http.get('*/api/auth/me', () => HttpResponse.json({ message: '연결 실패' }, { status: 500 })));
    at(<RequireAuth />);
    expect(screen.getByRole('main').textContent).toBe('불러오는 중…');
    expect(await screen.findByRole('heading', { level: 1, name: '연결 실패' })).toBeTruthy();
    expect(screen.getAllByRole('main')).toHaveLength(1);
  });

  it('없는 주소 화면에는 큰 제목이 있다', () => {
    unread(0);
    at(<NotFoundPage />);
    expect(screen.getByRole('heading', { level: 1, name: '페이지가 없습니다' })).toBeTruthy();
  });
});
