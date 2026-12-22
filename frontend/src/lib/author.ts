/** 글 번호 · 쪽 번호로 받는 주소 조각 — 숫자만, 다룰 수 있는 크기까지(1e3 · 99999999999999999999 같은 것은 null). */
export function parseCount(s: string | null | undefined, max = Number.MAX_SAFE_INTEGER): number | null {
  if (s == null || !/^\d{1,15}$/.test(s)) return null;
  const n = Number(s);
  return Number.isSafeInteger(n) && n <= max ? n : null;
}
