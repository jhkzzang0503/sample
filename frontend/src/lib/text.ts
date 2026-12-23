// 제목은 100자까지 (#133). 서버와 같게 코드포인트로 센다 — 한글 · 이모지도 한 글자.
export const TITLE_MAX = 100;
// 내용 4000자 (#940 · 작성자는 로그인한 회원의 닉네임이라 입력하지 않는다 #1071). 내용은 서버 DB 칸이 UTF-16 단위라 그 길이로도 잘라 준다.
export const CONTENT_MAX = 4000;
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

/** 소개 한 줄의 한도 — 서버(ProfileRules.BIO_MAX)와 같은 60자, 같은 방법(코드포인트)으로 센다 (#1112). */
export const BIO_MAX = 60;

/** 읽는 데 걸리는 시간(분) — 분당 500자로 어림해 올림, 짧아도 1분 (#1115). */
export const readMinutes = (s: string) => Math.max(1, Math.ceil(countChars(s) / 500));

/** 미리보기용으로 코드포인트 기준 n 자까지만 — 넘으면 「…」 (#1115). */
export const clip = (s: string, n: number) => (countChars(s) > n ? `${cutChars(s, n)}…` : s);
