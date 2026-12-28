// 관리자 회원 검색 (#1287) — 「그 닉네임의 회원이 없어요」는 지금 찾는 말의 답을 받았을 때만
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AlertsProvider } from '@/lib/alerts';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import AdminPage from './AdminPage';

const empty = { content: [], totalPages: 0, totalElements: 0, page: 0, size: 10 };

describe('관리자 회원 검색', () => {
  it('0건 뒤 다른 말로 찾으면 답이 오기 전에는 불러오는 중, 실패하면 오류만 보인다', async () => {
    let release = () => {};
    const held = new Promise<void>((r) => (release = r));
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'adm', nickname: '관', bio: '', admin: true })),
      http.get('*/api/admin/reports', () => HttpResponse.json({ ...empty, open: 0 })),
      http.get('*/api/admin/members', async ({ request }) => {
        if (new URL(request.url).searchParams.get('q') !== '둘째') return HttpResponse.json(empty);
        await held;
        return HttpResponse.json({ message: '서버 오류' }, { status: 500 });
      }),
    );
    render(
      <MemoryRouter>
        <QueryClientProvider client={createQueryClient()}>
          <AuthProvider>
            <AlertsProvider>
              <AdminPage />
            </AlertsProvider>
          </AuthProvider>
        </QueryClientProvider>
      </MemoryRouter>,
    );
    fireEvent.click(await screen.findByRole('button', { name: '회원' }));
    const search = (word: string) => {
      fireEvent.change(screen.getByLabelText('닉네임으로 찾기'), { target: { value: word } });
      fireEvent.click(screen.getByRole('button', { name: '찾기' }));
    };
    await screen.findByText('회원이 없어요.');
    search('첫째');
    await screen.findByText('「첫째」 닉네임의 회원이 없어요.');
    search('둘째');
    expect(screen.queryByText(/닉네임의 회원이 없어요/)).toBeNull();
    expect(screen.getByText('불러오는 중…')).toBeTruthy();
    release();
    await screen.findByText('서버 오류');
    expect(screen.queryByText(/회원이 없어요/)).toBeNull();
    expect(screen.queryByText('불러오는 중…')).toBeNull();
  });
});
