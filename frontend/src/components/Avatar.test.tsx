// 프로필 사진이 없거나 못 불러올 때의 기본 아이콘 (#1112 · #1478)
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { Avatar } from './Avatar';

describe('프로필 기본 아이콘', () => {
  it('사진이 없으면 닉네임 첫 글자가 보인다', () => {
    const { container } = render(<Avatar name="홍길동" photo={null} />);
    expect(screen.getByText('홍')).toBeTruthy();
    expect(container.querySelector('img')).toBeNull();
  });

  it('사진을 불러오지 못하면 닉네임 첫 글자로 바뀐다', () => {
    const { container } = render(<Avatar name="홍길동" photo="/api/images/1" />);
    const img = container.querySelector('img')!;
    expect(img.getAttribute('src')).toBe('/api/images/1');
    expect(screen.queryByText('홍')).toBeNull();
    fireEvent.error(img);
    expect(screen.getByText('홍')).toBeTruthy();
    expect(container.querySelector('img')).toBeNull();
  });
});
