import type { KeyboardEvent } from 'react';
import { COMMENT_MAX } from '@/api';

export const grad = 'bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)]';
export const len = (s: string) => Array.from(s).length;
/** 글자 수는 코드포인트로 — 이모지 · 한글도 한 글자 (서버와 같다) */
export const clamp = (s: string) => (len(s) > COMMENT_MAX ? Array.from(s).slice(0, COMMENT_MAX).join('') : s);
// 한글 조합 중의 Enter 는 글자를 마치는 키다 — 등록으로 보지 않는다
export const enter = (fn: () => void) => (e: KeyboardEvent) => {
  if (e.key === 'Enter' && !e.nativeEvent.isComposing) {
    e.preventDefault();
    fn();
  }
};
