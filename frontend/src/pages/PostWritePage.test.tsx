// 맡긴 글 (#1287) — 사진만 있는 새 글도 되살아남 · 「버리기」 · 다른 글의 수정 · 올리기 성공 · 로그아웃 · 새로 고침 전 묻기
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { Link, MemoryRouter, Route, Routes } from 'react-router-dom';
import { delay, http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { REQUEST_TIMEOUT_MS } from '@/api/http';
import { RequireAuth } from '@/components/RequireAuth';
import { AuthProvider, useAuth } from '@/lib/auth';
import { dropDraftExcept, forgetDrafts, peekDraft, saveDraft } from '@/lib/draft';
import { createQueryClient } from '@/lib/query';
import PostWritePage from './PostWritePage';

const ME = { loginId: 'kim', nickname: '김', bio: '' };
const BOARDS = [{ id: 1, name: '자유', writable: true, adminOnly: false, intro: '' }];
const PHOTO = { id: 7, url: '/api/images/7', attached: false };
const draft = (more: object = {}) => ({ loginId: 'kim', postId: null, boardId: 1, title: '', content: '', ...more });

const basic = () => [
  http.get('*/api/auth/me', () => HttpResponse.json(ME)),
  http.get('*/api/boards', () => HttpResponse.json(BOARDS)),
  http.delete('*/api/uploads/:id', () => new HttpResponse(null, { status: 204 })),
];

function Out() {
  const { logout, login } = useAuth();
  return (
    <>
      <button type="button" onClick={() => void login('lee', 'x')}>
        다른 회원 로그인
      </button>
      <button type="button" onClick={() => void logout()}>
        나가기
      </button>
      <Link to="/posts/3/edit">다른 글 수정</Link>
      <Link to="/write">새 글</Link>
    </>
  );
}

function show(at = '/write') {
  return render(
    <MemoryRouter initialEntries={[at]}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Out />
          <Routes>
            <Route element={<RequireAuth />}>
              <Route path="/write" element={<PostWritePage />} />
              <Route path="/posts/:id/edit" element={<PostWritePage />} />
            </Route>
            <Route path="/login" element={<p>로그인 화면</p>} />
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
}

/** 새로 고침 · 탭 닫기를 브라우저가 물으려 하는가 */
const asks = () => !window.dispatchEvent(new Event('beforeunload', { cancelable: true }));
const title = () => screen.getByLabelText<HTMLInputElement>('제목');

describe('글쓰기의 맡긴 글', () => {
  beforeEach(() => {
    forgetDrafts();
    dropDraftExcept('kim');
  });

  it('사진만 넣은 새 글은 게시판 요청이 늦게 로그인 만료로 끝나도 다시 맡긴다', async () => {
    saveDraft(draft({ photos: [PHOTO] }));
    server.use(
      http.get('*/api/boards', async () => {
        await delay(50);
        return new HttpResponse(null, { status: 401 });
      }),
      ...basic(), // 앞에 적은 것이 먼저 답한다
    );
    show();
    await screen.findByText('로그인 화면');
    await waitFor(() => expect(peekDraft('kim')?.photos).toEqual([PHOTO]));
  });

  it('「버리기」를 누르면 빈 칸이 되고, 시간 초과였던 글이라도 다시 맡기지 않는다', async () => {
    saveDraft(draft({ title: '늦은 글', content: '본문', unsure: true }));
    server.use(...basic());
    const view = show();
    await waitFor(() => expect(title().value).toBe('늦은 글'));
    fireEvent.click(screen.getByRole('button', { name: '버리기' }));
    expect(title().value).toBe('');
    expect(asks()).toBe(false);
    view.unmount();
    expect(peekDraft('kim')).toBeNull();
  });

  it('시간 초과였던 글을 모두 지우고 떠나면 빈 글을 맡기지 않는다', async () => {
    saveDraft(draft({ title: '늦은 글', unsure: true }));
    server.use(...basic());
    const view = show();
    await waitFor(() => expect(title().value).toBe('늦은 글'));
    fireEvent.change(title(), { target: { value: '' } });
    view.unmount();
    expect(peekDraft('kim')).toBeNull();
  });

  it('다른 글의 수정을 열어도 맡긴 새 글이 남는다', async () => {
    saveDraft(draft({ title: '맡긴 새 글' }));
    server.use(
      ...basic(),
      http.get('*/api/posts/3', () => HttpResponse.json({ id: 3, title: '옛 글', content: '내용', boardId: 1, boardName: '자유', mine: true, images: [] })),
    );
    show('/posts/3/edit');
    await waitFor(() => expect(title().value).toBe('옛 글'));
    expect(peekDraft('kim')?.title).toBe('맡긴 새 글');
    expect(asks()).toBe(false); // 고친 것이 없다
    fireEvent.change(title(), { target: { value: '고친 글' } });
    expect(asks()).toBe(true);
  });

  it('새 글은 쓴 것이 있을 때만 묻고, 올리기에 성공하면 묻지 않고 맡긴 것도 지운다', async () => {
    server.use(
      ...basic(),
      http.post('*/api/posts', () => HttpResponse.json({ id: 9, boardName: '자유' })),
    );
    show();
    await screen.findByRole('button', { name: '자유' });
    expect(asks()).toBe(false);
    fireEvent.change(title(), { target: { value: '제목' } });
    fireEvent.change(screen.getByLabelText('내용'), { target: { value: '본문' } });
    expect(asks()).toBe(true);
    saveDraft(draft({ title: '앞에 맡긴 것' }));
    fireEvent.click(screen.getByRole('button', { name: '올리기' }));
    await screen.findByText('글을 올렸어요');
    expect(asks()).toBe(false);
    expect(peekDraft('kim')).toBeNull();
  });

  it('로그아웃하면 맡긴 글이 지워지고, 내려가는 화면이 다시 맡기지 않는다', async () => {
    saveDraft(draft({ title: '늦은 글', unsure: true }));
    server.use(
      ...basic(),
      http.post('*/api/auth/logout', () => new HttpResponse(null, { status: 204 })),
    );
    show();
    await waitFor(() => expect(title().value).toBe('늦은 글'));
    fireEvent.click(screen.getByRole('button', { name: '나가기' }));
    await screen.findByText('로그인 화면');
    expect(peekDraft('kim')).toBeNull();
  });

  it('보낸 뒤 로그인이 바뀌었으면 시간 초과가 나도 앞 회원의 글을 맡기지 않는다', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    try {
      let sent = false;
      server.use(
        ...basic(),
        http.post('*/api/posts', async () => {
          sent = true;
          await delay('infinite');
          return new HttpResponse(null);
        }),
        http.post('*/api/auth/logout', () => new HttpResponse(null, { status: 204 })),
        http.post('*/api/auth/login', () => HttpResponse.json({ loginId: 'lee', nickname: '이', bio: '' })),
      );
      show();
      await screen.findByRole('button', { name: '자유' });
      fireEvent.change(title(), { target: { value: '앞 회원의 글' } });
      fireEvent.change(screen.getByLabelText('내용'), { target: { value: '본문' } });
      fireEvent.click(screen.getByRole('button', { name: '올리기' }));
      await waitFor(() => expect(sent).toBe(true));
      fireEvent.click(screen.getByRole('button', { name: '나가기' }));
      await screen.findByText('로그인 화면');
      fireEvent.click(screen.getByRole('button', { name: '다른 회원 로그인' }));
      // 로그인이 끝나면 다시 맡길 수 있다 — 새 회원이 맡겨 둔 새 글
      await waitFor(() => {
        saveDraft({ loginId: 'lee', postId: null, boardId: 1, title: '새 회원의 글', content: '' });
        expect(peekDraft('lee')).not.toBeNull();
      });
      await vi.advanceTimersByTimeAsync(REQUEST_TIMEOUT_MS + 1000);
      expect(peekDraft('lee')?.title).toBe('새 회원의 글');
      expect(peekDraft('kim')).toBeNull();
    } finally {
      vi.useRealTimers();
    }
  });
});

// 고치기 화면에서 지운 뒤 돌아갈 곳 (#1243 에서 된 것 · #1354 에서 시험)
describe('고치기 화면에서 글을 지운 뒤 「목록으로」', () => {
  beforeEach(() => {
    forgetDrafts();
    dropDraftExcept('kim');
  });

  it.each([
    ['홈', 3, '/', '/'],
    ['검색', 4, '/search?q=a', '/search?q=a'],
    ['내 활동', 5, '/profile?tab=saves', '/profile?tab=saves'],
    ['온 곳을 모름', 6, undefined, '/boards'],
  ])('%s', async (_, id, from, to) => {
    // 지운 글 번호는 기억되므로(뒤로 가기) 경우마다 다른 번호를 쓴다
    server.use(
      ...basic(),
      http.get(`*/api/posts/${id}`, () => HttpResponse.json({ id, boardId: 1, boardName: '자유', title: '지울 글', content: '본문', mine: true, images: [] })),
      http.delete(`*/api/posts/${id}`, () => new HttpResponse(null, { status: 204 })),
    );
    render(
      <MemoryRouter initialEntries={[{ pathname: `/posts/${id}/edit`, state: from ? { from } : undefined }]}>
        <QueryClientProvider client={createQueryClient()}>
          <AuthProvider>
            <Routes>
              <Route element={<RequireAuth />}>
                <Route path="/posts/:id/edit" element={<PostWritePage />} />
              </Route>
            </Routes>
          </AuthProvider>
        </QueryClientProvider>
      </MemoryRouter>,
    );
    fireEvent.click(await screen.findByRole('button', { name: '글 삭제' }));
    fireEvent.click(screen.getByRole('button', { name: /^(삭제|지우기|삭제하기)$/ }));
    expect((await screen.findByRole('link', { name: '목록으로' })).getAttribute('href')).toBe(to);
  });
});
