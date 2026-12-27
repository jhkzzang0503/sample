// 글 목록 시험 (#1250) — 불러오기를 옮겨도 그대로여야 하는 동작(늦게 온 응답 · 실패 안내와 다시 시도 · 없는 게시판 · 거르는 주소로 바로 들어오기)과 5분 기억(돌아오면 바로 뜨고 뒤에서 한 번 다시 받는다)
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { QueryClientProvider, useQueryClient } from '@tanstack/react-query';
import { Link, MemoryRouter, Route, Routes } from 'react-router-dom';
import { delay, http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { RequireAuth } from '@/components/RequireAuth';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient, forgetPostLists } from '@/lib/query';
import PostListPage from './PostListPage';

const ME = { loginId: 'kim', nickname: '김', bio: '' };
const BOARDS = [
  { id: 1, name: '자유', writable: true, adminOnly: false, intro: '' },
  { id: 2, name: '질문', writable: true, adminOnly: false, intro: '' },
];
const post = (id: number, title: string, boardId = 1) => ({
  id,
  title,
  content: '',
  author: '김',
  createdAt: '2026-12-01T00:00:00Z',
  boardId,
  boardName: BOARDS.find((b) => b.id === boardId)?.name ?? '',
  viewCount: 0,
  solved: false,
  commentCount: 0,
  answerCount: 0,
  likeCount: 0,
});
const pageOf = (content: unknown[]) => ({ content, totalElements: content.length, totalPages: content.length ? 1 : 0, page: 0, size: 10 });

/** 글 화면 자리 — 목록으로 돌아오는 길과, 글을 지운 화면이 하는 일(받아 둔 목록 버리기)만 있다 */
function PostStub() {
  const client = useQueryClient();
  return (
    <>
      <Link to="/boards">목록으로 돌아가기</Link>
      <button type="button" onClick={() => forgetPostLists(client)}>
        지우기
      </button>
    </>
  );
}

/** 실제 화면(main.tsx · App.tsx)과 같은 공통 규칙 · 같은 문(로그인한 뒤에만 뜬다)으로 띄운다 */
function show(at: string) {
  return render(
    <MemoryRouter initialEntries={[at]}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Routes>
            <Route element={<RequireAuth />}>
              <Route path="/boards" element={<PostListPage />} />
              {/* 글 화면 자리 — 목록으로 돌아오는 길만 있다 */}
              <Route path="/posts/:id" element={<PostStub />} />
            </Route>
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
}

/** 글 목록 요청을 게시판 · 거르기로 갈라 답한다 — seen 에 받은 주소(쿼리)를 적는다 */
function posts(seen: string[], answer: (q: URLSearchParams) => Response | Promise<Response>) {
  return http.get('*/api/posts', ({ request }) => {
    const q = new URL(request.url).searchParams;
    seen.push(q.toString());
    return answer(q);
  });
}

describe('글 목록', () => {
  it('앞 게시판의 응답이 늦게 와도 뒤 게시판에 나오지 않는다', async () => {
    let release = () => {};
    const held = new Promise<void>((r) => (release = r));
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(ME)),
      http.get('*/api/boards', () => HttpResponse.json(BOARDS)),
      http.get('*/api/posts/answer-stats', () => HttpResponse.json({ total: 1, solved: 0, solvedPercent: 0, firstAnswerMinutes: null })),
      posts([], async (q) => {
        if (q.get('board') === '1') {
          await held;
          return HttpResponse.json(pageOf([post(1, '늦게 온 자유 글')]));
        }
        return HttpResponse.json(pageOf([post(2, '질문 글', 2)]));
      }),
    );
    show('/boards?board=1');
    fireEvent.click(await screen.findByRole('link', { name: '질문' }));
    expect(await screen.findByText('질문 글')).toBeTruthy();

    release();
    await delay(150);
    expect(screen.queryByText('늦게 온 자유 글')).toBeNull();
    expect(screen.getByText('질문 글')).toBeTruthy();
  });

  it('실패하면 안내와 「다시 시도」를 보이고 스스로 다시 보내지 않는다 — 누르면 목록이 나온다', async () => {
    const seen: string[] = [];
    let ok = false;
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(ME)),
      http.get('*/api/boards', () => HttpResponse.json(BOARDS)),
      posts(seen, () => (ok ? HttpResponse.json(pageOf([post(1, '다시 받은 글')])) : HttpResponse.error())),
    );
    show('/boards');
    expect(await screen.findByText('서버에 연결할 수 없습니다')).toBeTruthy();
    // 자동 재시도가 켜져 있으면(첫 재시도는 1초 뒤) 여기서 요청이 늘어난다
    await delay(1300);
    expect(seen.length).toBe(1);

    ok = true;
    fireEvent.click(screen.getByRole('button', { name: '다시 시도' }));
    expect(await screen.findByText('다시 받은 글')).toBeTruthy();
    expect(screen.queryByText('서버에 연결할 수 없습니다')).toBeNull();
    expect(seen.length).toBe(2);
  });

  it('없는 게시판이면 안내를 보인다 — 서버가 404 로 답한 번호도, 숫자가 아닌 주소(글을 받지 않는다)도', async () => {
    const seen: string[] = [];
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(ME)),
      http.get('*/api/boards', () => HttpResponse.json(BOARDS)),
      posts(seen, () => HttpResponse.json({ message: '게시판이 없습니다' }, { status: 404 })),
    );
    const first = show('/boards?board=99');
    expect(await screen.findByText('없는 게시판이거나 주소가 잘못되었습니다.')).toBeTruthy();
    expect(seen.length).toBe(1);
    first.unmount();

    show('/boards?board=abc');
    expect(await screen.findByText('없는 게시판이거나 주소가 잘못되었습니다.')).toBeTruthy();
    await delay(150);
    expect(seen.length).toBe(1);
  });

  it('거르는 주소로 바로 들어오면 게시판 목록이 온 뒤에 거른 글만 한 번 받고, 질문 게시판의 숫자를 보인다', async () => {
    const seen: string[] = [];
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(ME)),
      http.get('*/api/boards', async () => {
        await delay(100);
        return HttpResponse.json(BOARDS);
      }),
      http.get('*/api/posts/answer-stats', () => HttpResponse.json({ total: 7, solved: 3, solvedPercent: 43, firstAnswerMinutes: 5 })),
      posts(seen, () => HttpResponse.json(pageOf([post(2, '답 기다리는 질문', 2)]))),
    );
    show('/boards?board=2&status=waiting');
    expect(await screen.findByText('답 기다리는 질문')).toBeTruthy();
    expect(await screen.findByText('43%')).toBeTruthy();
    await waitFor(() => expect(screen.getByRole('button', { name: /답 기다림/ }).getAttribute('aria-pressed')).toBe('true'));
    await delay(150);
    // 거르지 않은 목록을 먼저 받았다가 다시 받지 않는다
    expect(seen).toEqual(['page=0&size=10&board=2&status=waiting']);
  });

  it('글을 보고 돌아오면 받아 둔 목록이 바로 뜨고 뒤에서 한 번만 다시 받아 바뀐 것을 갈아 끼운다 — 다시 받다 실패하면 목록을 둔 채 안내한다', async () => {
    const seen: string[] = [];
    let titles = ['처음 글'];
    let ok = true;
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(ME)),
      http.get('*/api/boards', () => HttpResponse.json(BOARDS)),
      posts(seen, async () => {
        await delay(100);
        return ok ? HttpResponse.json(pageOf(titles.map((t, i) => post(i + 1, t)))) : HttpResponse.error();
      }),
    );
    show('/boards');
    fireEvent.click(await screen.findByText('처음 글'));
    titles = ['새로 올라온 글', '처음 글'];
    fireEvent.click(await screen.findByRole('link', { name: '목록으로 돌아가기' }));
    // 응답(100ms)을 기다리지 않고 받아 둔 목록이 바로 보인다
    expect(screen.getByText('처음 글')).toBeTruthy();
    expect(screen.queryByText('새로 올라온 글')).toBeNull();
    expect(await screen.findByText('새로 올라온 글')).toBeTruthy();
    await delay(150);
    expect(seen.length).toBe(2); // 처음 한 번 · 돌아와서 한 번

    // 뒤에서 다시 받다 실패 — 목록은 그대로 두고 안내와 「다시 시도」를 보인다
    fireEvent.click(screen.getByText('처음 글'));
    ok = false;
    fireEvent.click(await screen.findByRole('link', { name: '목록으로 돌아가기' }));
    expect(await screen.findByText('서버에 연결할 수 없습니다')).toBeTruthy();
    expect(screen.getByText('새로 올라온 글')).toBeTruthy();
    expect(screen.getByRole('button', { name: '다시 시도' })).toBeTruthy();
  });

  it('글을 쓰거나 고치거나 지운 뒤 돌아오면 옛 목록을 먼저 보이지 않고 새로 받은 목록만 보인다', async () => {
    const seen: string[] = [];
    let titles = ['지울 글', '남는 글'];
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(ME)),
      http.get('*/api/boards', () => HttpResponse.json(BOARDS)),
      posts(seen, async () => {
        await delay(100);
        return HttpResponse.json(pageOf(titles.map((t, i) => post(i + 1, t))));
      }),
    );
    show('/boards');
    fireEvent.click(await screen.findByText('지울 글'));
    fireEvent.click(await screen.findByRole('button', { name: '지우기' }));
    titles = ['남는 글'];
    let stale = false;
    const watch = new MutationObserver(() => {
      if (screen.queryByText('지울 글')) stale = true;
    });
    watch.observe(document.body, { childList: true, subtree: true, characterData: true });
    fireEvent.click(screen.getByRole('link', { name: '목록으로 돌아가기' }));
    expect(await screen.findByText('남는 글')).toBeTruthy();
    watch.disconnect();
    expect(stale).toBe(false);
  });
});
