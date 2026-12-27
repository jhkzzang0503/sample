// 순수 함수 시험 (#1253)
import { describe, expect, it } from 'vitest';
import { cutChars, pageItems } from './text';

describe('pageItems', () => {
  it('처음 · 끝 · 현재 ±2 만 보이고 사이는 …', () => {
    expect(pageItems(5, 12)).toEqual([0, '…', 3, 4, 5, 6, 7, '…', 11]);
  });
});

describe('cutChars', () => {
  it('이모지도 한 글자로 세어 자른다', () => {
    expect(cutChars('가😀나다', 2)).toBe('가😀');
  });
});
