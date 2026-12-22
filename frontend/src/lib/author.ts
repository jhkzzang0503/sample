// 글을 올린 뒤에도 작성자 이름을 남긴다 — 이 탭이 열려 있는 동안만(새로 고치면 지워짐 · 저장소에 넣지 않음).
let last = '';
export const getLastAuthor = () => last;
export const setLastAuthor = (name: string) => {
  last = name;
};

/** 글 번호 · 쪽 번호로 받는 주소 조각 — 숫자만, 다룰 수 있는 크기까지(1e3 · 99999999999999999999 같은 것은 null). */
export function parseCount(s: string | null | undefined, max = Number.MAX_SAFE_INTEGER): number | null {
  if (s == null || !/^\d{1,15}$/.test(s)) return null;
  const n = Number(s);
  return Number.isSafeInteger(n) && n <= max ? n : null;
}
