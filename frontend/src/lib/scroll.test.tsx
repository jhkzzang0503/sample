// 보던 자리 기억 (#1243 · #1498)
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, fireEvent, render, screen } from '@testing-library/react';
import { useLayoutEffect } from 'react';
import { Link, MemoryRouter, Route, Routes, useNavigate } from 'react-router-dom';
import { QueryClientProvider } from '@tanstack/react-query';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { Layout } from '@/components/Layout';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import { useScrollMemory } from './scroll';

let y = 0;
const scrolled = (to: number) => {
  y = to;
  window.dispatchEvent(new Event('scroll'));
};
beforeEach(() => {
  y = 0;
  Object.defineProperty(window, 'scrollY', { configurable: true, get: () => y });
  vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
});
afterEach(() => vi.restoreAllMocks());

function List() {
  useScrollMemory(true);
  return (
    <>
      <Link to="/post">글 열기</Link>
      <Link to="/list?page=2">다음 쪽</Link>
      <Link to="/other">다른 화면</Link>
    </>
  );
}
/** 화면이 바뀌는 도중 — 새 화면이 짧아 맨 위로 줄며 난 알림. 새 화면의 layout effect 는 앞 화면의 useEffect 정리보다 먼저 돈다. */
function Post() {
  const nav = useNavigate();
  useLayoutEffect(() => scrolled(0), []);
  return <button onClick={() => nav(-1)}>뒤로</button>;
}
// key — 적어 둔 자리는 시험 사이에도 남으므로 시험마다 다른 기록 칸에서 연다
const open = (key: string) =>
  render(
    <MemoryRouter initialEntries={[{ pathname: '/list', key }]}>
      <Routes>
        <Route path="/list" element={<List />} />
        <Route path="/post" element={<Post />} />
      </Routes>
    </MemoryRouter>,
  );
const go = async (name: string) => {
  await act(async () => {
    fireEvent.click(screen.getByText(name));
  });
};

/** 공통 틀(Layout) 안의 목록에서 시작한다 — 맨 위로 올리는 것은 Layout 이 맡는다. */
async function openInLayout(key: string) {
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'a', nickname: '연습', bio: '' })),
    http.get('*/api/alerts/count', () => HttpResponse.json({ unread: 0 })),
  );
  function Page() {
    const nav = useNavigate();
    return (
      <>
        <List />
        <button onClick={() => nav(-1)}>뒤로</button>
      </>
    );
  }
  render(
    <MemoryRouter initialEntries={[{ pathname: '/list', key }]}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Routes>
            <Route element={<Layout />}>
              <Route path="/list" element={<Page />} />
              <Route path="/other" element={<p>다른 곳</p>} />
            </Route>
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
  await screen.findAllByText('연습');
}

describe('보던 자리', () => {
  it('화면을 떠나는 도중에 맨 위 스크롤 알림이 와도 적어 둔 자리로 되돌린다', async () => {
    open('leave');
    act(() => scrolled(300));
    await go('글 열기');
    await go('뒤로');
    expect(window.scrollTo).toHaveBeenLastCalledWith(0, 300);
  });

  it('새로 연 화면은 되돌리지 않고, 맨 위에서 떠난 목록은 맨 위로 돌아온다', async () => {
    open('top');
    expect(window.scrollTo).not.toHaveBeenCalled();
    act(() => scrolled(300));
    act(() => scrolled(0));
    await go('글 열기');
    await go('뒤로');
    expect(window.scrollTo).toHaveBeenLastCalledWith(0, 0);
  });

  it('쪽을 넘기면 맨 위에서 시작하고, 뒤로 오면 앞 쪽의 보던 자리다', async () => {
    await openInLayout('paging');
    act(() => scrolled(300));
    await go('다음 쪽');
    expect(window.scrollTo).toHaveBeenLastCalledWith(0, 0);
    await go('뒤로');
    expect(window.scrollTo).toHaveBeenLastCalledWith(0, 300);
  });

  it('다른 화면을 새로 열면 맨 위에서 시작한다', async () => {
    await openInLayout('push');
    act(() => scrolled(300));
    await go('다른 화면');
    expect(window.scrollTo).toHaveBeenLastCalledWith(0, 0);
  });
});
