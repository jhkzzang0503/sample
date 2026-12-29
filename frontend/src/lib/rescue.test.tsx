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
import PostDetailPage from '@/pages/PostDetailPage';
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

function Out({ to = '/profile', label = '내 정보로' }) {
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
      <Link to={to}>{label}</Link>
    </>
  );
}

function show({ path = '/profile', element = <ProfilePage />, route = '/profile', label = '내 정보로' } = {}) {
  render(
    <MemoryRouter initialEntries={[path]}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Out to={path} label={label} />
          <Routes>
            <Route element={<RequireAuth />}>
              <Route path={route} element={element} />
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
/** 저장(또는 press 가 누르는 것)하다가 401 — 로그인 화면이 된다 */
async function cutOff(api: ReturnType<typeof serve>, press = () => click('저장')) {
  api.endSession();
  press();
  await screen.findByText('로그인 화면');
}
/** beforeOpen — 로그인한 뒤 화면을 열기 전에 볼 것(화면이 열리면 맡긴 것을 스스로 지운다) */
async function loginAgain(who: '김' | '이', link = '내 정보로', beforeOpen = () => {}) {
  click(`${who} 로그인`);
  await screen.findByText(`지금: ${who === '김' ? 'kim' : 'lee'}`);
  beforeOpen();
  fireEvent.click(screen.getByRole('link', { name: link }));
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

// ---- 글 상세의 댓글 · 답글 · 신고 (#1478) ----
const POST = {
  id: 1,
  title: '읽던 글',
  content: '본문',
  boardId: 1,
  boardName: '자유',
  author: '글쓴이',
  mine: false,
  createdAt: '2026-12-01T00:00:00Z',
  viewCount: 0,
  likeCount: 0,
  answerCount: 0,
  commentCount: 1,
  solved: false,
};
const COMMENT = {
  id: 7,
  parentId: null,
  author: '댓글이',
  postAuthor: false,
  mine: false,
  deleted: false,
  content: '먼저 달린 댓글',
  createdAt: '2026-12-01T00:00:00Z',
  likeCount: 0,
  liked: false,
};
/** 글 상세를 연다. 댓글 · 신고 보내기는 세션이 끝난 것(401)으로 답한다 */
async function openPost(logout: number) {
  const api = serve(logout);
  const ended = () => new HttpResponse(null, { status: 401 });
  server.use(
    http.get('*/api/posts', () => HttpResponse.json({ ...NONE, content: [] })),
    http.get('*/api/posts/1', () => HttpResponse.json(POST)),
    http.get('*/api/posts/1/comments', () => HttpResponse.json([COMMENT])),
    http.post('*/api/posts/1/comments', ended),
    http.post('*/api/posts/1/report', ended),
    http.post('*/api/comments/7/report', ended),
  );
  show({ path: '/posts/1', element: <PostDetailPage />, route: '/posts/:id', label: '글로' });
  await screen.findByText('먼저 달린 댓글');
  return api;
}
const field = (name: string) => screen.getByLabelText<HTMLInputElement>(name, { selector: 'textarea, input' });
const write = (name: string, value: string) => fireEvent.change(field(name), { target: { value } });
function writeCommentAndReply() {
  write('댓글 쓰기', '적던 댓글');
  click('답글');
  write('답글 쓰기', '적던 답글');
}
function writeReport(open: string) {
  click(open);
  click('욕설 · 비방');
  write('자세한 내용', '적던 신고');
}
/** 되살아난 신고 창 — 누구의 무엇인지 · 고른 사유 · 적던 내용 */
async function expectReport(target: string) {
  const dialog = await screen.findByRole('dialog');
  expect(dialog.textContent).toContain(target);
  expect(screen.getByRole('button', { name: '욕설 · 비방' }).getAttribute('aria-pressed')).toBe('true');
  expect(field('자세한 내용').value).toBe('적던 신고');
}

describe('글 상세에서 로그인이 끊겼을 때 맡긴 것', () => {
  beforeEach(() => {
    forgetDrafts();
    dropDraftExcept('kim');
  });

  it('댓글 · 답글은 같은 회원이 다시 로그인하면 되살아난다', async () => {
    const api = await openPost(204);
    writeCommentAndReply();
    await cutOff(api, () => click('등록'));
    await loginAgain('김', '글로');
    await screen.findByText('먼저 달린 댓글');
    expect(field('댓글 쓰기').value).toBe('적던 댓글');
    expect(field('답글 쓰기').value).toBe('적던 답글');
  });

  it.each([
    ['글 신고', '이 글 신고', '글쓴이님의 글'],
    ['댓글 신고', '댓글이님의 댓글 신고', '댓글이님의 댓글'],
  ])('%s에 적던 것은 같은 회원이 다시 로그인하면 되살아난다', async (_, open, target) => {
    const api = await openPost(204);
    writeReport(open);
    await cutOff(api, () => click('신고'));
    await loginAgain('김', '글로');
    await expectReport(target);
  });

  it.each([
    ['댓글 · 답글', writeCommentAndReply, ['comment:1', 'reply:1']],
    ['글 신고', () => writeReport('이 글 신고'), ['report-post:1']],
    ['댓글 신고', () => writeReport('댓글이님의 댓글 신고'), ['report-comment:1']],
  ])('%s: 스스로 로그아웃하면 되살아나지 않는다', async (_, writeSome, keys) => {
    await openPost(401); // 세션이 이미 끝난 채 로그아웃 — 화면이 쓰던 것을 맡긴 뒤에 버려야 한다
    writeSome();
    click('나가기');
    await screen.findByText('지금: 없음');
    await loginAgain('김', '글로', () => {
      for (const key of keys) expect(peekNote('kim', key)).toBeNull();
    });
    await screen.findByText('먼저 달린 댓글');
    expect(field('댓글 쓰기').value).toBe('');
    expect(screen.queryByLabelText('답글 쓰기')).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();
  });
});
