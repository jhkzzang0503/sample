// 내 활동 시험 (#1250) — 불러오기를 옮겨도 그대로여야 하는 동작(늦게 온 응답 · 실패 안내와 다시 시도)과 공통 규칙(스스로 다시 받지 않기 · 회원이 바뀌면 앞 회원 자료 안 보이기)
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { focusManager, onlineManager, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { delay, http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AuthProvider, useAuth } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import { MyActivity } from './MyActivity';

const A = { loginId: 'kim', nickname: '같은이름', bio: '' };
// 닉네임이 같은 다른 회원 — key 에 닉네임만 있고 회원이 없으면 앞 회원의 목록을 그대로 쓰게 된다
const B = { loginId: 'lee', nickname: '같은이름', bio: '' };

const post = (id: number, title: string) => ({
  id,
  boardName: '자유',
  title,
  author: '같은이름',
  createdAt: '2026-12-01T00:00:00Z',
  likeCount: 0,
  commentCount: 0,
});
const pageOf = (content: unknown[]) => ({ content, totalElements: content.length, totalPages: 1, page: 0, size: 10 });

/** 로그인한 회원이 있을 때만 내 활동을 보인다 — 실제 화면의 RequireAuth 자리 */
function Gate({ children }: { children: ReactNode }) {
  return useAuth().member ? <>{children}</> : <p>로그인 안 함</p>;
}

/** 화면을 그대로 둔 채 회원만 바꾸는 단추 — 가장 나쁜 경우(내 활동이 떠 있는 채 회원이 바뀜)를 만든다 */
function Switch() {
  const { member, login, logout } = useAuth();
  return (
    <>
      <span data-testid="who">{member?.loginId ?? ''}</span>
      <button type="button" onClick={() => void login(B.loginId, 'test-only')}>
        다른 회원으로
      </button>
      <button type="button" onClick={() => void logout()}>
        나가기
      </button>
    </>
  );
}

/** 실제 화면(main.tsx)과 같은 공통 규칙으로 띄운다. gate — 로그인했을 때만 내 활동을 보일지. */
function show(gate = true) {
  const client = createQueryClient();
  const view = render(
    <MemoryRouter initialEntries={['/profile']}>
      <QueryClientProvider client={client}>
        <AuthProvider>
          {gate ? (
            <>
              <Switch />
              <Gate>
                <MyActivity />
              </Gate>
            </>
          ) : (
            <>
              <Switch />
              <MyActivity />
            </>
          )}
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
  return { client, ...view };
}

describe('내 활동', () => {
  it('앞 탭의 응답이 늦게 와도 뒤 탭에 나오지 않는다', async () => {
    let release = () => {};
    const held = new Promise<void>((r) => (release = r));
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(A)),
      http.get('*/api/me/posts', async () => {
        await held;
        return HttpResponse.json(pageOf([post(1, '늦게 온 쓴 글')]));
      }),
      http.get('*/api/me/comments', () =>
        HttpResponse.json(pageOf([{ id: 7, postId: 2, postTitle: '댓글 단 글', boardName: '자유', content: '내 댓글', createdAt: '2026-12-01T00:00:00Z' }])),
      ),
    );
    show();
    fireEvent.click(await screen.findByRole('button', { name: '댓글' }));
    expect(await screen.findByText('댓글 단 글')).toBeTruthy();

    release();
    await delay(150);
    expect(screen.queryByText('늦게 온 쓴 글')).toBeNull();
    expect(screen.getByText('댓글 단 글')).toBeTruthy();
  });

  it('실패하면 안내와 「다시 시도」를 보이고 스스로 다시 보내지 않는다 — 누르면 불러오는 중을 거쳐 목록이 나온다', async () => {
    let calls = 0;
    let ok = false;
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(A)),
      http.get('*/api/me/posts', async () => {
        calls += 1;
        if (!ok) return HttpResponse.error();
        await delay(100);
        return HttpResponse.json(pageOf([post(1, '다시 받은 글')]));
      }),
    );
    show();
    expect((await screen.findByRole('alert')).textContent).toContain('서버에 연결할 수 없습니다');
    // 자동 재시도가 켜져 있으면(첫 재시도는 1초 뒤) 여기서 요청이 늘어난다
    await delay(1300);
    expect(calls).toBe(1);

    ok = true;
    fireEvent.click(screen.getByRole('button', { name: '다시 시도' }));
    await waitFor(() => expect(screen.getByRole('status').textContent).toContain('불러오는 중'));
    expect(screen.queryByRole('alert')).toBeNull();
    expect(await screen.findByText('다시 받은 글')).toBeTruthy();
    expect(calls).toBe(2);
  });

  it('창으로 돌아오거나 망이 다시 이어져도 스스로 다시 받지 않는다', async () => {
    let calls = 0;
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(A)),
      http.get('*/api/me/posts', () => {
        calls += 1;
        return HttpResponse.json(pageOf([post(1, '쓴 글')]));
      }),
    );
    show();
    expect(await screen.findByText('쓴 글')).toBeTruthy();
    // 「창으로 돌아옴」 · 「망이 다시 이어짐」을 라이브러리의 스위치로 알린다 — 기본값이면 여기서 다시 받는다
    try {
      // 화면에 뜬 바로 그 순간에는 스위치를 눌러도 다시 받지 않았다(이유는 확인 못 함) — 잠깐 뒤에 눌러야 기본값일 때 실패한다
      await delay(150);
      focusManager.setFocused(false);
      focusManager.setFocused(true);
      await delay(150);
      expect(calls).toBe(1);
      onlineManager.setOnline(false);
      onlineManager.setOnline(true);
      await delay(150);
      expect(calls).toBe(1);
    } finally {
      focusManager.setFocused(undefined);
      onlineManager.setOnline(true);
    }
  });

  it('회원이 바뀌면 앞 회원의 줄이 한 번도 보이지 않고, 로그인 · 로그아웃 · 세션 끝마다 쓰이지 않는 받아 둔 자료를 지운다', async () => {
    let who = A;
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(who)),
      http.post('*/api/auth/login', () => {
        who = B;
        return HttpResponse.json(B);
      }),
      http.post('*/api/auth/logout', () => new HttpResponse(null, { status: 204 })),
      http.get('*/api/me/posts', async () => {
        if (who === A) return HttpResponse.json(pageOf([post(1, '앞 회원의 글')]));
        await delay(100);
        return HttpResponse.json(pageOf([post(2, '뒤 회원의 글')]));
      }),
      http.get('*/api/me/comments', () => HttpResponse.json({ message: '로그인이 필요합니다' }, { status: 401 })),
    );
    const { client } = show(false);
    const drop = vi.spyOn(client, 'removeQueries');
    expect(await screen.findByText('앞 회원의 글')).toBeTruthy();

    // 화면이 바뀔 때마다 본다 — 뒤 회원으로 보이는 동안 앞 회원의 줄이 함께 있던 순간이 있었는지
    let leaked = false;
    const watch = new MutationObserver(() => {
      if (screen.getByTestId('who').textContent === B.loginId && screen.queryByText('앞 회원의 글')) leaked = true;
    });
    watch.observe(document.body, { childList: true, subtree: true, characterData: true });

    fireEvent.click(screen.getByRole('button', { name: '다른 회원으로' }));
    expect(await screen.findByText('뒤 회원의 글')).toBeTruthy();
    watch.disconnect();
    expect(leaked).toBe(false);
    expect(screen.queryByText('앞 회원의 글')).toBeNull();
    expect(drop).toHaveBeenCalledTimes(1);
    expect(drop).toHaveBeenLastCalledWith({ type: 'inactive' });

    // 세션이 끝난 응답(401) — 받는 중이던 요청의 오류 안내는 그대로 나오고 회원 상태가 비워진다
    fireEvent.click(screen.getByRole('button', { name: '댓글' }));
    expect((await screen.findByRole('alert')).textContent).toContain('로그인이 필요합니다');
    expect(screen.getByTestId('who').textContent).toBe('');
    // 이 시험 화면은 회원이 없어져도 내 활동이 떠 있어(실제 화면은 로그인으로 옮겨 간다) 회원 없는 key 로 한 번 더 받아 401 이 두 번 온다 — 그래서 횟수는 「늘었다」로만 본다
    const afterEnd = drop.mock.calls.length;
    expect(afterEnd).toBeGreaterThan(1);

    fireEvent.click(screen.getByRole('button', { name: '나가기' }));
    await waitFor(() => expect(drop.mock.calls.length).toBeGreaterThan(afterEnd));
  });

  it('로그아웃하거나 세션이 끝나 화면이 내려가면 받아 둔 자료가 메모리에 남지 않고, 그 순간 요청이 더 나가지 않는다', async () => {
    let calls = 0;
    server.use(
      http.get('*/api/auth/me', () => HttpResponse.json(A)),
      http.post('*/api/auth/logout', () => new HttpResponse(null, { status: 204 })),
      http.get('*/api/me/posts', () => {
        calls += 1;
        return HttpResponse.json(pageOf([post(1, '앞 회원의 글')]));
      }),
      http.get('*/api/me/saves', () => {
        calls += 1;
        return HttpResponse.json(pageOf([]));
      }),
      http.get('*/api/me/comments', () => HttpResponse.json({ message: '로그인이 필요합니다' }, { status: 401 })),
    );
    // 로그아웃 — 다른 탭을 다녀와 보고 있지 않은 자료와 보고 있는 자료가 함께 있다
    const first = show();
    expect(await screen.findByText('앞 회원의 글')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: '저장한 글' }));
    expect(await screen.findByText('아직 저장한 글이 없어요')).toBeTruthy();
    expect(first.client.getQueryCache().getAll().length).toBe(2);
    fireEvent.click(screen.getByRole('button', { name: '나가기' }));
    expect(await screen.findByText('로그인 안 함')).toBeTruthy();
    expect(first.client.getQueryCache().getAll()).toEqual([]);
    // 회원이 바뀌는 순간 요청이 더 나가지 않는다
    await delay(150);
    expect(calls).toBe(2);
    first.unmount();

    // 세션 끝(401)
    const second = show();
    expect(await screen.findByText('앞 회원의 글')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: '댓글' }));
    expect(await screen.findByText('로그인 안 함')).toBeTruthy();
    expect(second.client.getQueryCache().getAll()).toEqual([]);
  });
});
