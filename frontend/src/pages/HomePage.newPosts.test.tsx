// 홈의 새 글 알림 (#1123)
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AuthProvider } from '@/lib/auth';
import { NEW_POSTS_POLL_MS } from '@/lib/newPosts';
import { QueryClientProvider } from '@tanstack/react-query';
import { createQueryClient } from '@/lib/query';
import HomePage from './HomePage';

const card = (id: number, title: string) => ({
  id,
  title,
  preview: '',
  boardId: 1,
  boardName: '자유',
  author: `회원${id}`,
  authorPhoto: null,
  createdAt: '2026-12-27T00:00:00Z',
  viewCount: 0,
  likeCount: 0,
  commentCount: 0,
  myReaction: null,
});

let fresh: ReturnType<typeof card>[] = [];
let checks: string[] = [];
let lists = 0;
let checkStatus = 200;
let addStatus = 200;
let hidden = false;

beforeEach(() => {
  fresh = [];
  checks = [];
  lists = 0;
  checkStatus = 200;
  addStatus = 200;
  hidden = false;
  vi.useFakeTimers({ shouldAdvanceTime: true });
  vi.spyOn(document, 'hidden', 'get').mockImplementation(() => hidden);
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ id: 1, loginId: 'me', nickname: '나', admin: false, bio: '', photo: null })),
    http.get('*/api/home', () => HttpResponse.json({ boards: [], notice: null, week: { posts: 0, comments: 0, likes: 0 }, today: { posts: 1, comments: 0 } })),
    http.get('*/api/home/posts', ({ request }) => {
      const q = new URL(request.url).searchParams;
      if (q.has('after')) {
        if (addStatus !== 200) return HttpResponse.json({ message: '실패' }, { status: addStatus });
        return HttpResponse.json({ posts: fresh.filter((p) => p.id > Number(q.get('after'))) });
      }
      lists++;
      return HttpResponse.json({ sort: q.get('sort'), posts: [card(10, '있던 글')], latestId: 10 });
    }),
    http.get('*/api/home/new', ({ request }) => {
      const after = new URL(request.url).searchParams.get('after')!;
      checks.push(`${after} ${request.headers.get('X-Background')}`);
      if (checkStatus !== 200) return HttpResponse.json({ message: '실패' }, { status: checkStatus });
      return HttpResponse.json({ posts: fresh.filter((p) => p.id > Number(after)).map((p) => ({ id: p.id, author: p.author })) });
    }),
  );
});
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

async function open() {
  render(
    <QueryClientProvider client={createQueryClient()}>
      <MemoryRouter>
        <AuthProvider>
          <HomePage />
        </AuthProvider>
      </MemoryRouter>
    </QueryClientProvider>,
  );
  await screen.findByText('있던 글');
  await settle(); // 확인 타이머가 걸린 뒤에 시계를 돌린다
}
// 확인 간격만큼 지난 뒤, 보낸 요청의 답이 올 때까지 조금 더
const tick = async () => {
  await act(() => vi.advanceTimersByTimeAsync(NEW_POSTS_POLL_MS));
  await settle();
};
// 흉내 서버의 답은 진짜 시간이 흘러야 온다 — 가짜 시계를 켜기 전의 setTimeout 으로 기다린다
const realTimeout = globalThis.setTimeout;
const settle = () => act(() => new Promise<void>((r) => void realTimeout(r, 100)));
const see = () => screen.queryByRole('button', { name: '보기' });
const titles = () => [...document.querySelectorAll('article > a')].map((a) => a.textContent);

describe('홈의 새 글 알림', () => {
  it('새 글이 없으면 알림이 없고 목록을 다시 받지 않는다 · 스스로 보낸 요청으로 확인한다', async () => {
    await open();
    await tick();
    await tick();
    expect(checks).toEqual(['10 poll', '10 poll']);
    expect(see()).toBeNull();
    expect(lists).toBe(1);
  });

  it('새 글이 오면 알리고, 누르면 맨 위에 더하고, 오늘 새 글을 올린다', async () => {
    await open();
    fresh = [card(11, '새로 온 글')];
    await tick();
    expect(screen.getByRole('status').textContent).toBe('회원11님이 새 글을 올렸어요');
    expect(titles()).toEqual(['있던 글']); // 누르기 전에는 목록이 그대로
    fireEvent.click(see()!);
    fireEvent.click(see()!); // 연타
    await settle();
    expect(titles()).toEqual(['새로 온 글', '있던 글']);
    expect(see()).toBeNull();
    expect(lists).toBe(1);
    expect(document.querySelector('article')!.className).toContain('pop-in');
    await tick();
    expect(checks.at(-1)).toBe('11 poll');
    expect(see()).toBeNull();
  });

  it('여러 개면 개수로 적고, 화면 읽기에는 처음 한 번만 알린다', async () => {
    await open();
    fresh = [card(11, 'a')];
    await tick();
    fresh = [card(12, 'b'), card(11, 'a')];
    await tick();
    expect(screen.getAllByText('새 글 2개가 올라왔어요')).toHaveLength(1); // 보이는 글자 — 읽어 주는 칸은 그대로
    expect(screen.getByRole('status').textContent).toBe('회원11님이 새 글을 올렸어요');
  });

  it('닫으면 그보다 새 글이 오기 전에는 다시 뜨지 않는다', async () => {
    await open();
    fresh = [card(11, 'a')];
    await tick();
    fireEvent.click(screen.getByRole('button', { name: '새 글 알림 닫기' }));
    await tick();
    expect(see()).toBeNull();
    fresh = [card(12, 'b'), card(11, 'a')];
    await tick();
    expect(screen.getByRole('status').textContent).toBe('회원12님이 새 글을 올렸어요');
    fireEvent.click(see()!);
    await settle();
    expect(titles()).toEqual(['b', '있던 글']); // 닫은 글은 더하지 않는다
  });

  it('확인에 실패해도 보던 화면은 그대로고 다음 때 다시 확인한다', async () => {
    await open();
    checkStatus = 500;
    await tick();
    expect(titles()).toEqual(['있던 글']);
    expect(screen.queryByRole('alert')).toBeNull();
    checkStatus = 200;
    fresh = [card(11, 'a')];
    await tick();
    expect(see()).toBeTruthy();
  });

  it('화면이 숨은 동안은 쉬고 돌아오면 바로 확인한다', async () => {
    await open();
    hidden = true;
    await tick();
    await tick();
    expect(checks).toEqual([]);
    hidden = false;
    fresh = [card(11, 'a')];
    fireEvent(document, new Event('visibilitychange'));
    await settle();
    expect(checks).toEqual(['10 poll']);
    expect(see()).toBeTruthy();
  });

  it('확인이 401 이면 멈추고 화면을 옮기지 않는다', async () => {
    await open();
    checkStatus = 401;
    await tick();
    await tick();
    expect(checks).toHaveLength(1);
    expect(titles()).toEqual(['있던 글']);
  });

  it('더하기에 실패하면 알림이 남고 다시 누를 수 있다', async () => {
    await open();
    fresh = [card(11, '새로 온 글')];
    await tick();
    addStatus = 500;
    fireEvent.click(see()!);
    await settle();
    expect(screen.getByRole('alert').textContent).toBe('새 글을 불러오지 못했어요');
    expect(titles()).toEqual(['있던 글']);
    addStatus = 200;
    fireEvent.click(screen.getByRole('button', { name: '다시' }));
    await settle();
    expect(titles()).toEqual(['새로 온 글', '있던 글']);
  });

  it('누르기 전에 글이 지워졌으면 알림만 거둔다', async () => {
    await open();
    fresh = [card(11, 'a')];
    await tick();
    fresh = [];
    fireEvent.click(see()!);
    await settle();
    expect(see()).toBeNull();
    expect(titles()).toEqual(['있던 글']);
  });
});
