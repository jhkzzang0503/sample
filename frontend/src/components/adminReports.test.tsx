// 관리자 메뉴의 처리할 신고 수 (#1363)
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter, Route, Routes, useNavigate } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { Layout } from '@/components/Layout';
import { RequireAuth } from '@/components/RequireAuth';
import { AuthProvider, useAuth } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import AdminPage from '@/pages/AdminPage';
import AlertsPage from '@/pages/AlertsPage';
import ProfilePage from '@/pages/ProfilePage';

const empty = { content: [], totalPages: 0, totalElements: 0, page: 0, size: 10 };
const who = (nickname: string, admin = true) => ({ loginId: nickname, nickname, bio: '', admin });

/** reports 가 undefined 면 그 칸이 없는 응답. 돌려준 값을 바꾸면 다음 확인부터 그렇게 답한다. */
function serve(reports?: number) {
  const state = { reports, fail: false, asked: 0 };
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json(who('adm'))),
    http.get('*/api/alerts/count', () => {
      state.asked++;
      return state.fail ? HttpResponse.json({ message: '실패' }, { status: 500 }) : HttpResponse.json({ unread: 0, reports: state.reports });
    }),
    http.get('*/api/admin/reports', () => HttpResponse.json({ ...empty, open: state.reports ?? 0 })),
  );
  return state;
}

const Login = () => {
  const { login } = useAuth();
  const navigate = useNavigate();
  return <button onClick={() => void login('next', 'x').then(() => navigate('/x'))}>다음 사람 로그인</button>;
};

const app = (path: string) =>
  render(
    <MemoryRouter initialEntries={[path]}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Routes>
            <Route path="login" element={<Login />} />
            <Route element={<RequireAuth />}>
              <Route element={<Layout />}>
                <Route path="x" element={<p>본문</p>} />
                <Route path="alerts" element={<AlertsPage />} />
                <Route path="profile" element={<ProfilePage />} />
                <Route path="admin" element={<AdminPage />} />
              </Route>
            </Route>
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );

/** 탭으로 돌아온 것처럼 — 30초를 기다리지 않고 한 번 더 확인하게 한다 */
const again = async (state: { asked: number }) => {
  const before = state.asked;
  fireEvent(document, new Event('visibilitychange'));
  await waitFor(() => expect(state.asked).toBeGreaterThan(before));
  await tick();
};
const named = (name: string) => screen.queryAllByRole('link', { name });
/** 그려진 배지의 숫자 — 배지가 없으면 undefined */
const badge = (el: HTMLElement) => el.querySelector('[data-n]')?.getAttribute('data-n') ?? undefined;
const tick = () => new Promise((r) => setTimeout(r, 30));
/** 개수 답을 붙잡아 둔다 — 돌려준 목록의 함수를 부르는 차례대로 답이 나간다 */
function hold() {
  const held: ((reports: number) => void)[] = [];
  server.use(
    http.get('*/api/alerts/count', async () => {
      const reports = await new Promise<number>((r) => held.push(r));
      return HttpResponse.json({ unread: 0, reports });
    }),
  );
  return held;
}

const row = {
  id: 7,
  createdAt: '2026-12-01T00:00:00Z',
  kind: 'POST',
  title: '글',
  content: '내용',
  author: '남',
  reason: 'ABUSE',
  detail: null,
  status: 'WAIT',
  postId: 1,
  commentId: null,
  deleted: false,
  hidden: false,
  reporter: '회원',
};

describe('처리할 신고 수', () => {
  it.each([
    [3, '3'],
    [100, '99+'],
  ])('%i건 — 메뉴의 「관리자」에 보이고 읽어 주는 이름에 든다', async (n, shown) => {
    serve(n);
    app('/x');
    const links = await screen.findAllByRole('link', { name: `관리자, 처리할 신고 ${shown}` });
    expect(links).toHaveLength(3); // 위 한 줄 메뉴 · 왼쪽 메뉴 · 휴대폰 아래 메뉴(#1457)
    expect(links[0].textContent).toBe('관리자'); // 숫자는 글자가 아니라 CSS 로 그린다 (#1503)
    expect(badge(links[0])).toBe(shown);
    expect(links[0].querySelector('[data-n]')?.className).toContain('after:content-[attr(data-n)]'); // 이 클래스가 숫자를 그린다
  });

  it('없으면 숫자가 없고, 새로 들어오면 붙고, 확인에 실패하면 앞 숫자를 둔다', async () => {
    const state = serve(0);
    app('/x');
    await screen.findAllByRole('link', { name: '관리자' });
    await again(state);
    expect(named('관리자')[0].textContent).toBe('관리자');
    expect(badge(named('관리자')[0])).toBeUndefined();
    state.reports = 2;
    await again(state);
    expect(named('관리자, 처리할 신고 2')).toHaveLength(3);
    state.fail = true;
    await again(state);
    expect(named('관리자, 처리할 신고 2')).toHaveLength(3);
  });

  it('관리자가 아니면 메뉴에도 내 정보에도 숫자가 없다', async () => {
    const state = serve(3); // 서버는 보내지 않지만, 와도 화면에는 없어야 한다
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(who('kim', false))),
      http.get('*/api/me/*', () => HttpResponse.json(empty)),
    );
    app('/profile');
    await screen.findByRole('button', { name: '내 정보 고치기' });
    await again(state);
    expect(screen.queryByRole('link', { name: /관리자|처리할 신고/ })).toBeNull();
  });

  it('숫자가 있다가 칸이 없는 답이 오면 사라진다', async () => {
    const state = serve(3);
    app('/x');
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 3' });
    state.reports = undefined;
    await again(state);
    expect(screen.queryByRole('link', { name: /처리할 신고/ })).toBeNull();
    expect(named('관리자')[0].textContent).toBe('관리자');
    expect(badge(named('관리자')[0])).toBeUndefined();
  });

  it('늦게 온 옛 답은 새 수를 덮지 않는다', async () => {
    const state = serve(1);
    app('/x');
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 1' });
    const held = hold();
    fireEvent(document, new Event('visibilitychange'));
    fireEvent(document, new Event('visibilitychange'));
    await waitFor(() => expect(held).toHaveLength(2));
    held[1](5); // 나중에 보낸 확인이 먼저 답한다
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 5' });
    held[0](9);
    await tick();
    expect(named('관리자, 처리할 신고 5')).toHaveLength(3);
    expect(state.asked).toBeGreaterThan(0);
  });

  it('알림 화면이 목록을 받아도 그대로다', async () => {
    serve(4);
    const held = hold();
    server.use(http.get('*/api/alerts', () => HttpResponse.json({ items: [], unread: 2 })));
    app('/alerts');
    await screen.findByText('안 읽음 2'); // 목록이 먼저 — 화면이 안 읽은 수를 직접 정한 뒤에
    await waitFor(() => expect(held).toHaveLength(1));
    held[0](4); // 화면을 열 때의 확인이 답한다
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 4' });
  });

  it('로그아웃하고 다른 관리자가 들어오면 앞 사람의 수가 남지 않는다', async () => {
    const state = serve(5);
    server.use(
      http.post('*/api/auth/logout', () => new HttpResponse(null, { status: 204 })),
      http.post('*/api/auth/login', () => HttpResponse.json(who('next'))),
    );
    app('/x');
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 5' });
    fireEvent.click(screen.getByRole('button', { name: '로그아웃' }));
    state.fail = true; // 다음 사람의 확인이 아직 답을 못 받은 것과 같다
    fireEvent.click(await screen.findByRole('button', { name: '다음 사람 로그인' }));
    await waitFor(() => expect(screen.queryByRole('button', { name: '다음 사람 로그인' })).toBeNull());
    expect(screen.queryByRole('link', { name: /처리할 신고/ })).toBeNull();
  });

  it('내 정보의 「관리자 화면」에도 보인다', async () => {
    serve(2);
    server.use(http.get('*/api/me/*', () => HttpResponse.json(empty)));
    app('/profile');
    const link = await screen.findByRole('link', { name: '관리자 화면, 처리할 신고 2' });
    expect(link.textContent).toBe('관리자 화면');
    expect(badge(link)).toBe('2');
  });

  it('신고를 처리하면 30초를 기다리지 않고 메뉴의 수가 준다', async () => {
    const state = serve(1);
    server.use(
      http.get('*/api/admin/reports', () => HttpResponse.json({ ...empty, content: state.reports ? [row] : [], totalPages: 1, totalElements: 1, open: state.reports })),
      http.put('*/api/admin/reports/7/status', () => {
        state.reports = 0;
        return HttpResponse.json({ done: true });
      }),
    );
    app('/admin');
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 1' });
    fireEvent.click(await screen.findByRole('button', { name: '문제없음' }));
    await waitFor(() => expect(screen.queryByRole('link', { name: /처리할 신고/ })).toBeNull());
  });

  it('처리의 답이 오기 전에 화면을 떠나도 메뉴의 수는 다시 받고, 떠난 화면의 목록은 받지 않는다', async () => {
    const state = serve(1);
    let lists = 0;
    let answer = () => {};
    const waiting = new Promise<void>((r) => (answer = r));
    server.use(
      http.get('*/api/admin/reports', () => {
        lists++;
        return HttpResponse.json({ ...empty, content: [row], totalPages: 1, totalElements: 1, open: 1 });
      }),
      http.put('*/api/admin/reports/7/status', async () => {
        await waiting;
        state.reports = 0;
        return HttpResponse.json({ done: true });
      }),
      http.get('*/api/me/*', () => HttpResponse.json(empty)),
    );
    app('/admin');
    await screen.findAllByRole('link', { name: '관리자, 처리할 신고 1' });
    fireEvent.click(await screen.findByRole('button', { name: '문제없음' }));
    fireEvent.click(screen.getAllByRole('link', { name: /^내 정보$/ })[0]);
    await screen.findByRole('button', { name: '내 정보 고치기' });
    answer();
    await waitFor(() => expect(screen.queryByRole('link', { name: /처리할 신고/ })).toBeNull());
    expect(lists).toBe(1);
  });
});
