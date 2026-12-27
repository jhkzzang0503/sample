// 이 화면에서 지운 글의 번호 (#1243) — 지운 뒤 뒤로 가기로 지운 글 화면(상세 · 고치기)이 다시 나오지 않게 한다.
const gone = new Set<number>();
export const markGone = (id: number) => {
  gone.add(id);
};
export const isGone = (id: number | null) => id !== null && gone.has(id);
