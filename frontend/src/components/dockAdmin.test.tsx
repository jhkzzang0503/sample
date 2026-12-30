// 휴대폰 아래 메뉴의 「관리자」 칸은 관리자에게만 (#1457)
import { describe, expect, it } from 'vitest';
import { render, screen, within } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { Layout } from '@/components/Layout';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import { QueryClientProvider } from '@tanstack/react-query';

function open(admin: boolean, reports = 0, path = '/') {
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'a', nickname: '관', bio: '', admin })),
    http.get('*/api/alerts/count', () => HttpResponse.json({ unread: 0, reports })),
  );
  render(
    <MemoryRouter initialEntries={[path]}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Routes>
            <Route element={<Layout />}>
              <Route path="*" element={null} />
            </Route>
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
  return within(screen.getByRole('navigation', { name: '하단 메뉴' }));
}

describe('아래 메뉴의 관리자 칸', () => {
  it('관리자는 다섯 칸이고, 관리자 화면에서 켜지며 처리할 신고 수가 붙는다', async () => {
    const dock = open(true, 120, '/admin');
    const link = await dock.findByRole('link', { name: '관리자, 처리할 신고 99+' });
    expect(link.getAttribute('aria-current')).toBe('page');
    expect(link.querySelector('[data-n]')?.getAttribute('data-n')).toBe('99+');
    expect(dock.getAllByRole('link')).toHaveLength(5);
  });

  it('관리자가 아니면 네 칸 그대로다', async () => {
    open(false);
    await screen.findAllByText('관');
    const dock = within(screen.getByRole('navigation', { name: '하단 메뉴' }));
    expect(dock.getAllByRole('link')).toHaveLength(4);
    expect(dock.queryByText('관리자')).toBeNull();
  });
});
