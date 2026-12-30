// 정지된 회원에게는 정지 안내를 먼저 보인다 (#1503) — 문구는 서버(SecurityConfig.SuspendedFilter.MESSAGE)와 같다
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { alertCount, me } from '@/api';
import { getNewPosts } from '@/api/home';
import { RequireAuth } from '@/components/RequireAuth';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import LoginPage from '@/pages/LoginPage';

const KIM = { loginId: 'kim', nickname: '김', bio: '', admin: false };
const SUSPENDED = '이용이 정지된 계정입니다';
const ENDED = '로그인이 끝나 다시 로그인해 주세요';
const PLAIN = '로그인이 필요합니다';
const no = (message: string) => HttpResponse.json({ message }, { status: 401 });
const tick = () => new Promise((r) => setTimeout(r, 30));

/** 처음에는 로그인해 있다. 돌려준 answers 의 차례대로 /me 가 답하고, 다 쓰면 보통의 401 */
function serve() {
  const answers: (() => Response | Promise<Response>)[] = [() => HttpResponse.json(KIM)];
  server.use(
    http.get('*/api/auth/me', () => (answers.shift() ?? (() => no(PLAIN)))()),
    http.post('*/api/auth/login', () => HttpResponse.json(KIM)),
    http.get('*/api/alerts/count', () => no(SUSPENDED)),
    http.get('*/api/home/new', () => no(SUSPENDED)),
  );
  return answers;
}

async function show() {
  render(
    <MemoryRouter initialEntries={['/x']}>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <Routes>
            <Route element={<RequireAuth />}>
              <Route path="/x" element={<p>본문</p>} />
            </Route>
            <Route path="/login" element={<LoginPage />} />
            <Route path="/" element={<p>본문</p>} />
          </Routes>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
  await screen.findByText('본문');
}

/** 사람이 누른 요청 하나 */
const ask = () => me().catch(() => undefined);

describe('정지 안내', () => {
  it('사람의 요청이 정지 답을 받으면 로그인 화면의 안내가 정지이고, 다시 로그인하라는 말은 없다', async () => {
    const answers = serve();
    await show();
    answers.push(() => no(SUSPENDED));
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(SUSPENDED);
    expect(screen.queryByText(ENDED)).toBeNull();
  });

  it.each([
    ['알림 확인', () => alertCount(true)],
    ['새 글 확인', () => getNewPosts(0)],
  ])('%s이 정지를 먼저 받아도 화면은 그대로이고, 다음 사람 요청에서 정지 안내가 나온다', async (_, poll) => {
    serve();
    await show();
    await poll().catch(() => undefined);
    await tick();
    expect(screen.getByText('본문')).toBeTruthy();
    await ask(); // 세션은 이미 끝나 보통의 401
    expect((await screen.findByRole('status')).textContent).toBe(SUSPENDED);
  });

  it('보통의 401 이 먼저 오고 정지 답이 늦게 와도 안내가 정지로 바뀐다', async () => {
    const answers = serve();
    await show();
    let release = () => {};
    const held = new Promise<void>((r) => (release = r));
    answers.push(async () => {
      await held;
      return no(SUSPENDED);
    });
    const late = ask();
    await waitFor(() => expect(answers).toHaveLength(0));
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(ENDED);
    release();
    await late;
    await waitFor(() => expect(screen.getByRole('status').textContent).toBe(SUSPENDED));
  });

  it('정지가 아니라 로그인 시간이 끝났으면 지금처럼 다시 로그인 안내', async () => {
    serve();
    await show();
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(ENDED);
  });

  /** 답을 붙잡아 둔 /me 하나를 보낸다 — release 를 부르면 그 답이 나간다 */
  async function held(answers: ReturnType<typeof serve>, answer: () => Response) {
    let release = () => {};
    const wait = new Promise<void>((r) => (release = r));
    answers.push(async () => {
      await wait;
      return answer();
    });
    const sent = ask();
    await waitFor(() => expect(answers).toHaveLength(0));
    return async () => {
      release();
      await sent;
      await tick();
    };
  }

  const logIn = async () => {
    fireEvent.change(screen.getByLabelText('아이디'), { target: { value: 'lee' } });
    fireEvent.change(screen.getByLabelText('비밀번호'), { target: { value: 'x' } });
    fireEvent.click(screen.getByRole('button', { name: '로그인' }));
    await screen.findByText('본문');
  };

  it('정지를 안 뒤에 보낸 요청이 성공하면(다른 탭에서 로그인) 뒤의 만료는 다시 로그인 안내', async () => {
    const answers = serve();
    await show();
    await alertCount(true).catch(() => undefined);
    answers.push(() => HttpResponse.json(KIM));
    await ask();
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(ENDED);
  });

  it('정지를 알기 전에 보낸 요청의 성공이 늦게 와도 정지 안내가 남는다', async () => {
    const answers = serve();
    await show();
    const release = await held(answers, () => HttpResponse.json(KIM));
    await alertCount(true).catch(() => undefined);
    await release();
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(SUSPENDED);
  });

  it('로그인하기 전에 보낸 요청의 정지 답이 로그인한 뒤에 늦게 와도 정지 안내를 켜지 않는다', async () => {
    const answers = serve();
    await show();
    const release = await held(answers, () => no(SUSPENDED));
    await ask();
    await screen.findByRole('status');
    await logIn();
    await release();
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(ENDED);
  });

  it('정지 안내 뒤 다시 로그인했다가 끝나면 앞의 정지 안내가 남지 않는다', async () => {
    const answers = serve();
    await show();
    answers.push(() => no(SUSPENDED));
    await ask();
    await screen.findByText(SUSPENDED);
    await logIn();
    await ask();
    expect((await screen.findByRole('status')).textContent).toBe(ENDED);
  });
});
