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
