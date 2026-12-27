// 게시판 이름마다 정한 색 — 글쓰기 · 글 상세 시안 (#1115). 정하지 않은 이름(관리자가 만든 게시판)은 기본 색.
const TONE: Record<string, [string, string]> = {
  자유: ['#e8f3ff', '#1b64da'],
  질문: ['#fff4d6', '#8a5a00'],
  정보: ['#e5fbf1', '#0b7a54'],
  공지: ['#ffeef0', '#c92a3a'],
};
const DOT: Record<string, string> = { 자유: '#3182f6', 질문: '#f5b800', 정보: '#00a372' };

/** 이름표 바탕 · 글자색 */
export const boardTone = (name: string) => {
  const [bg, fg] = TONE[name] ?? ['#eeeeff', '#4646d8'];
  return { backgroundColor: bg, color: fg };
};
/** 고르기 알약 앞의 점 색 */
export const boardDot = (name: string) => DOT[name] ?? '#5b5bf7';

/** 「답 기다림 · 답변 · 해결」을 쓰는 게시판 이름 (#1117) — 서버도 이 이름으로 알아본다. 다른 게시판으로 옮긴 글에는 보이지 않는다. */
export const QUESTION_BOARD = '질문';
/** 질문 글의 상태 — 해결 > 답 기다림(답변 0) > 답변. 시안 질문 게시판의 색. */
export function questionStatus(p: { solved: boolean; answerCount: number }) {
  if (p.solved) return { label: '해결', bg: '#e5fbf1', fg: '#0b7a54' };
  if (p.answerCount === 0) return { label: '답 기다림', bg: 'rgba(240,68,82,0.08)', fg: 'var(--chip-waiting-fg)' };
  return { label: '답변', bg: 'var(--chip-answered-bg)', fg: 'var(--color-ink-sub)' };
}
