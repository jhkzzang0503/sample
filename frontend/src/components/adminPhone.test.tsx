// 관리자 표의 휴대폰 모양 (#1457) — 보이는 이름표를 붙여도 화면 낭독기가 듣는 표 머리 · 칸은 전과 같다
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AlertsProvider } from '@/lib/alerts';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import AdminPage from '@/pages/AdminPage';

const page = <T,>(content: T[]) => ({ content, totalPages: 1, totalElements: content.length, page: 0, size: 20 });

async function open(tab: string) {
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'adm', nickname: '관', bio: '', admin: true })),
    http.get('*/api/admin/reports', () => HttpResponse.json({ ...page([]), open: 0 })),
    http.get('*/api/admin/members', () => HttpResponse.json(page([{ id: 1, nickname: 'asdf', reportCount: 128, suspended: false, admin: true, me: false }]))),
    http.get('*/api/admin/boards', () => HttpResponse.json([{ id: 1, name: '자유', postCount: 1, hidden: false }])),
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
  fireEvent.click(await screen.findByRole('button', { name: tab }));
}

/** 화면에는 보이지만 읽어 주지 않는 부분을 뺀 글 */
function spoken(el: Element) {
  const copy = el.cloneNode(true) as Element;
  copy.querySelectorAll('[aria-hidden="true"]').forEach((e) => e.remove());
  return copy.textContent;
}
const shownOnly = (el: Element) => el.querySelector('[aria-hidden="true"]')?.textContent?.trim();

describe('관리자 표 — 휴대폰의 수 이름표', () => {
  it('회원: 「받은 신고」는 보이기만 하고, 표 머리 · 줄 머리 · 칸은 그대로 읽힌다', async () => {
    await open('회원');
    const head = await screen.findByRole('rowheader', { name: /^asdf ?\(관리자\)$/ }); // jsdom 은 조각 앞 띄어쓰기를 뺀다
    expect(head.textContent).toContain('asdf (관리자)');
    expect(screen.getAllByRole('columnheader').map((h) => h.textContent)).toEqual(['닉네임', '받은 신고', '상태', '처리']);
    const [count, state, action] = within(head.closest('tr')!).getAllByRole('cell');
    expect(shownOnly(count)).toBe('받은 신고');
    expect(spoken(count)).toBe('128건'); // 이름을 두 번 읽지 않는다
    expect(spoken(state)).toBe('이용 중');
    expect(spoken(action)).toBe('관리자는 정지할 수 없어요');
  });

  it('게시판: 「글」은 보이기만 한다', async () => {
    await open('게시판');
    const head = await screen.findByRole('rowheader', { name: '자유' });
    const [count] = within(head.closest('tr')!).getAllByRole('cell');
    expect(shownOnly(count)).toBe('글');
    expect(spoken(count)).toBe('1개');
  });
});
