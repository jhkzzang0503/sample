// 검색 결과가 없을 때의 안내 (#1124 · #1478)
import { describe, expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import SearchPage from './SearchPage';

describe('검색', () => {
  it('결과가 없으면 안내 글이 보인다', async () => {
    const asked: (string | null)[] = [];
    server.use(
      http.get('*/api/boards', () => HttpResponse.json([])),
      http.get('*/api/posts/search', ({ request }) => {
        asked.push(new URL(request.url).searchParams.get('q'));
        return HttpResponse.json({ content: [], page: 0, size: 10, totalPages: 0, totalElements: 0 });
      }),
    );
    render(
      <MemoryRouter initialEntries={['/search?q=없는말']}>
        <SearchPage />
      </MemoryRouter>,
    );
    expect(await screen.findByText('「없는말」에 맞는 글이 없어요')).toBeTruthy();
    expect(screen.getByText('낱말을 줄이거나 전체 게시판에서 찾아보세요')).toBeTruthy();
    expect(asked).toEqual(['없는말']);
  });
});
