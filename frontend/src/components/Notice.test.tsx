// 글 상태 시험 (#1253) — 글이 없을 때 안내와 목록으로 가는 길이 함께 보인다
import { describe, expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { Notice } from './Notice';

describe('Notice', () => {
  it('없는 글이면 안내와 「목록으로」 링크를 보인다', () => {
    render(
      <MemoryRouter>
        <Notice title="글을 찾을 수 없어요" detail="지워졌거나 주소가 잘못됐어요" />
      </MemoryRouter>,
    );
    expect(screen.getByText('글을 찾을 수 없어요')).toBeTruthy();
    expect(screen.getByRole('link', { name: '목록으로' }).getAttribute('href')).toBe('/boards');
  });
});
