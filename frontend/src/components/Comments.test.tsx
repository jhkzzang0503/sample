// 댓글에 쓰던 것 (#1287) — 두 댓글 칸을 오가도 줄바꿈이 남고, 답글 칸을 닫았다 열어도 쓰던 것이 남는다
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AuthProvider } from '@/lib/auth';
import { createQueryClient } from '@/lib/query';
import { Comments } from './Comments';
import { LikeScope } from './LikeScope';

const comment = (id: number) => ({
  id,
  parentId: null,
  author: `글쓴이${id}`,
  postAuthor: false,
  mine: false,
  deleted: false,
  content: `댓글 ${id}`,
  createdAt: '2026-12-01T00:00:00Z',
  likeCount: 0,
  liked: false,
});

function show() {
  server.use(
    http.get('*/api/auth/me', () => HttpResponse.json({ loginId: 'kim', nickname: '김', bio: '' })),
    http.get('*/api/posts/1/comments', () => HttpResponse.json([comment(1), comment(2)])),
  );
  render(
    <MemoryRouter>
      <QueryClientProvider client={createQueryClient()}>
        <AuthProvider>
          <LikeScope postId={1} initial={{ my: null, LIKE: 0, HELPFUL: 0, FUNNY: 0 }}>
            <Comments postId={1} say={() => {}} onChanged={() => {}} />
          </LikeScope>
        </AuthProvider>
      </QueryClientProvider>
    </MemoryRouter>,
  );
}
const field = (name: string) => screen.getByLabelText<HTMLTextAreaElement>(name, { selector: 'textarea, input' });

describe('댓글에 쓰던 것', () => {
  it('아래 입력줄에서 이어 써도 줄바꿈이 남는다', async () => {
    show();
    await screen.findByText('댓글 1');
    fireEvent.change(field('댓글 쓰기'), { target: { value: '첫 줄\n둘째 줄' } });
    const bottom = field('댓글 쓰기 (아래 입력줄)');
    expect(bottom.value).toBe('첫 줄\n둘째 줄');
    fireEvent.change(bottom, { target: { value: bottom.value + '!' } });
    expect(field('댓글 쓰기').value).toBe('첫 줄\n둘째 줄!');
  });

  it('답글 칸을 닫았다 열거나 다른 답글 칸을 다녀와도 쓰던 것이 남는다', async () => {
    show();
    await screen.findByText('댓글 1');
    const [first, second] = screen.getAllByRole('button', { name: '답글' });
    fireEvent.click(first);
    fireEvent.change(field('답글 쓰기'), { target: { value: '첫 답글' } });
    fireEvent.click(first);
    fireEvent.click(second);
    expect(field('답글 쓰기').value).toBe('');
    fireEvent.click(first);
    expect(field('답글 쓰기').value).toBe('첫 답글');
  });
});
