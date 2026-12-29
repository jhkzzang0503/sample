// 홈의 네 영역과 글 · 공지가 없을 때의 안내 (#1122 · #1478)
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AuthProvider } from '@/lib/auth';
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

function show({ popular = [] as ReturnType<typeof card>[], latest = [] as ReturnType<typeof card>[], notice = null as object | null }) {
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'kim', nickname: '김', bio: '', admin: false })),
    http.get('*/api/home', () =>
      HttpResponse.json({ boards: [{ id: 1, name: '자유', count: 3 }], notice, week: { posts: 0, comments: 0, likes: 0 }, today: { posts: 0, comments: 0 } }),
    ),
    http.get('*/api/home/posts', ({ request }) => {
      const sort = new URL(request.url).searchParams.get('sort');
      return HttpResponse.json({ sort, posts: sort === 'latest' ? latest : popular, latestId: 0 });
    }),
  );
  render(
    <QueryClientProvider client={createQueryClient()}>
      <MemoryRouter>
        <AuthProvider>
          <HomePage />
        </AuthProvider>
      </MemoryRouter>
    </QueryClientProvider>,
  );
}
const sortTo = (name: string) => fireEvent.click(screen.getByRole('link', { name }));
const href = (link: HTMLElement) => link.getAttribute('href');

describe('홈', () => {
  it('인기 글 · 최신 글을 정렬로 오간다', async () => {
    show({ popular: [card(1, '인기 있는 글')], latest: [card(2, '방금 올라온 글')] });
    await screen.findByRole('link', { name: '인기 있는 글' });
    sortTo('최신');
    await screen.findByRole('link', { name: '방금 올라온 글' });
    expect(screen.queryByRole('link', { name: '인기 있는 글' })).toBeNull();
    sortTo('인기');
    await screen.findByRole('link', { name: '인기 있는 글' });
    expect(screen.queryByRole('link', { name: '방금 올라온 글' })).toBeNull();
  });

  it('게시판 바로가기와 공지가 보인다', async () => {
    show({ notice: { id: 99, title: '점검 안내', author: '운영', createdAt: '2026-12-27T00:00:00Z' } });
    expect(href(await screen.findByRole('link', { name: /점검 안내/ }))).toBe('/posts/99');
    // 좁은 화면의 알약 줄과 넓은 화면의 옆 칸
    for (const area of [screen.getByRole('navigation', { name: '게시판 바로가기' }), screen.getByRole('region', { name: '게시판 바로가기' })]) {
      expect(href(within(area).getByRole('link', { name: /전체/ }))).toBe('/boards');
      expect(href(within(area).getByRole('link', { name: /자유/ }))).toBe('/boards?board=1');
    }
  });

  it('글과 공지가 없으면 안내 글이 보인다', async () => {
    show({});
    expect(await screen.findByText('최근 7일 동안 올라온 글이 없어요')).toBeTruthy();
    expect(screen.getByText('「최신」에서 이전 글을 볼 수 있어요')).toBeTruthy();
    expect(await screen.findByText('아직 공지가 없어요')).toBeTruthy();
    sortTo('최신');
    expect(await screen.findByText('아직 글이 없어요')).toBeTruthy();
    expect(screen.getByText('처음으로 글을 남기면 동료들이 읽어 줄 거예요')).toBeTruthy();
  });
});
