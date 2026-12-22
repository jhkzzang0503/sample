// 제목은 100자까지 (#133). 서버와 같게 코드포인트로 센다 — 한글 · 이모지도 한 글자.
export const TITLE_MAX = 100;
// 내용 4000자 · 작성자 20자 (#940). 내용은 서버 DB 칸이 UTF-16 단위라 그 길이로도 잘라 준다.
export const CONTENT_MAX = 4000;
export const AUTHOR_MAX = 20;
export const countChars = (s: string) => Array.from(s).length;
export const cutChars = (s: string, max: number) => Array.from(s).slice(0, max).join('');
export const cutContent = (s: string) => {
  const t = cutChars(s, CONTENT_MAX);
  if (t.length <= CONTENT_MAX) return t;
  let out = '';
  for (const ch of Array.from(t)) {
    if (out.length + ch.length > CONTENT_MAX) break;
    out += ch;
  }
  return out;
};
// 내용 칸에서 센 글자 수 — 남은 글자는 코드포인트 · UTF-16 중 더 적게 남은 쪽
export const contentLeft = (s: string) => Math.min(CONTENT_MAX - countChars(s), CONTENT_MAX - s.length);

/** 페이지 버튼 번호 (0부터). 처음 · 끝 · 현재 ±2 만 보이고 사이는 '…' (#134). */
export function pageItems(current: number, total: number): (number | '…')[] {
  const items: (number | '…')[] = [];
  for (let i = 0; i < total; i++) {
    if (i === 0 || i === total - 1 || Math.abs(i - current) <= 2) items.push(i);
    else if (items[items.length - 1] !== '…') items.push('…');
  }
  return items;
}
