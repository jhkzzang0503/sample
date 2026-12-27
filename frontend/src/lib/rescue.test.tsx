// 로그인이 끊겼을 때 맡긴 것 (#1354) — 같은 회원이 다시 로그인하면 되살리고, 스스로 로그아웃했거나 다른 회원이면 되살리지 않는다
import { beforeEach, describe, expect, it } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { Link, MemoryRouter, Route, Routes } from 'react-router-dom';
import { delay, http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { me } from '@/api';
import { RequireAuth } from '@/components/RequireAuth';
import { AuthProvider, useAuth } from '@/lib/auth';
import { dropDraftExcept, dropNote, forgetDrafts, peekDraft, peekNote, saveDraft, saveNote } from '@/lib/draft';
import { createQueryClient } from '@/lib/query';
import ProfilePage from '@/pages/ProfilePage';

const KIM = { loginId: 'kim', nickname: '김', bio: '', admin: false };
const LEE = { loginId: 'lee', nickname: '이', bio: '', admin: false };
const NONE = { items: [], page: 0, size: 10, totalPages: 0, totalElements: 0 };

/** logout — 로그아웃 요청의 답. 'offline' 은 연결이 끊긴 것 */
function serve(logout: number | 'offline' | 'slow-offline') {
  let signedIn = true;
  server.use(
    http.get('*/api/auth/me', () => (signedIn ? HttpResponse.json(KIM) : new HttpResponse(null, { status: 401 }))),
    http.put('*/api/auth/me', () => new HttpResponse(null, { status: 401 })),
    http.post('*/api/auth/login', async ({ request }) => {
      const id = ((await request.json()) as { loginId: string }).loginId;
      signedIn = true;
      return HttpResponse.json(id === 'kim' ? KIM : LEE);
    }),
    http.post('*/api/auth/logout', async () => {
      if (logout === 'offline') return HttpResponse.error();
      if (logout === 'slow-offline') {
        await delay(50);
        return HttpResponse.error();
      }
      return new HttpResponse(null, { status: logout });
    }),
    http.get('*/api/me/*', () => HttpResponse.json(NONE)),
  );
  return {
    endSession: () => {
      signedIn = false;
    },
  };
}

function Out() {
  const { login, logout, member } = useAuth();
  return (
    <>
      <p>지금: {member?.loginId ?? '없음'}</p>
      <button type="button" onClick={() => void login('kim', 'x')}>
        김 로그인
      </button>
      <button type="button" onClick={() => void login('lee', 'x')}>
        이 로그인
      </button>
      <button type="button" onClick={() => void logout().catch(() => undefined)}>
        나가기
      </button>
      <button type="button" onClick={() => void me().catch(() => undefined)}>
        다른 요청
      </button>
      <Link to="/profile">내 정보로</Link>
    </>
  );
}

function show() {
  render(
    <MemoryRouter initialEntries={['/profile']}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Out />
          <Routes>
            <Route element={<RequireAuth />}>
              <Route path="/profile" element={<ProfilePage />} />
            </Route>
            <Route path="/login" element={<p>로그인 화면</p>} />
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
}

const click = (name: string) => fireEvent.click(screen.getByRole('button', { name }));
const nick = () => screen.getByLabelText<HTMLInputElement>('닉네임');
async function startEditing() {
  fireEvent.click(await screen.findByRole('button', { name: '내 정보 고치기' }));
  fireEvent.change(nick(), { target: { value: '적던이름' } });
}
/** 저장하다가 401 — 로그인 화면이 된다 */
async function cutOff(api: ReturnType<typeof serve>) {
  api.endSession();
  click('저장');
  await screen.findByText('로그인 화면');
}
async function loginAgain(who: '김' | '이') {
  click(`${who} 로그인`);
  await screen.findByText(`지금: ${who === '김' ? 'kim' : 'lee'}`);
  fireEvent.click(screen.getByRole('link', { name: '내 정보로' }));
}

describe('로그인이 끊겼을 때 맡긴 것', () => {
  beforeEach(() => {
    forgetDrafts();
    dropNote('profile');
    dropDraftExcept('kim');
  });

  it('같은 회원이 다시 로그인하면 적던 닉네임이 안내와 함께 되살아난다', async () => {
    const api = serve(204);
    show();
    await startEditing();
    await cutOff(api);
    await loginAgain('김');
    expect((await screen.findByLabelText<HTMLInputElement>('닉네임')).value).toBe('적던이름');
    expect(screen.getByText('로그인이 끝나기 전에 고치던 내용을 되살렸습니다')).toBeTruthy();
  });

  it('다른 회원이 로그인하면 보이지 않는다', async () => {
    const api = serve(204);
    show();
    await startEditing();
    await cutOff(api);
    await loginAgain('이');
    await screen.findByRole('button', { name: '내 정보 고치기' });
    expect(screen.queryByLabelText('닉네임')).toBeNull();
    expect(peekNote('kim', 'profile')).toBeNull();
  });

  it('세션이 끝난 채 로그아웃하면 같은 회원이 다시 로그인해도 되살아나지 않는다', async () => {
    serve(401);
    show();
    await startEditing();
    saveDraft({ loginId: 'kim', postId: null, boardId: 1, title: '새 글', content: '' });
    saveNote('kim', 'comment:3', '댓글');
    click('나가기');
    await screen.findByText('지금: 없음');
    await loginAgain('김');
    await screen.findByRole('button', { name: '내 정보 고치기' });
    expect(screen.queryByLabelText('닉네임')).toBeNull();
    expect(peekNote('kim', 'comment:3')).toBeNull();
    expect(peekDraft('kim')).toBeNull();
  });

  it('로그아웃 답을 기다리다 다른 요청의 401 로 화면이 내려간 뒤 연결이 끊겨도 버린다', async () => {
    const api = serve('slow-offline');
    show();
    await startEditing();
    saveNote('kim', 'comment:3', '댓글');
    api.endSession();
    click('나가기');
    click('다른 요청');
    await screen.findByText('지금: 없음');
    await waitFor(() => expect(peekNote('kim', 'comment:3')).toBeNull());
    expect(peekNote('kim', 'profile')).toBeNull();
  });

  it('로그아웃이 실패해 로그인이 남아 있으면 버리지 않는다', async () => {
    serve('offline');
    show();
    await startEditing();
    saveNote('kim', 'comment:3', '댓글');
    click('나가기');
    await new Promise((r) => setTimeout(r, 50));
    expect(screen.getByText('지금: kim')).toBeTruthy();
    expect(nick().value).toBe('적던이름');
    expect(peekNote('kim', 'comment:3')).toBe('댓글');
  });
});
