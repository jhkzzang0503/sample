import { countChars, cutChars } from '@/lib/text';

/** 검색어 최대 글자 수 (#1124) — 서버(PostSearch.Q_MAX)와 같은 50, 같은 방법(코드포인트)으로 센다. */
export const SEARCH_MAX = 50;

/** 찾을 곳 — 값은 서버의 field 와 같다. */
export type SearchField = 'all' | 'title' | 'content' | 'author';
export const FIELDS: { value: SearchField; label: string }[] = [
  { value: 'all', label: '모두' },
  { value: 'title', label: '제목' },
  { value: 'content', label: '내용' },
  { value: 'author', label: '작성자' },
];
export const parseField = (s: string | null): SearchField => FIELDS.find((f) => f.value === s)?.value ?? 'all';

/** 글자 하나를 소문자로 — 길이가 달라지는 글자(İ 같은 것)는 그대로 둔다. 그래야 소문자로 바꾼 글과 원문의 자리가 어긋나지 않는다. */
const fold = (ch: string) => {
  const l = ch.toLowerCase();
  return l.length === ch.length ? l : ch;
};

export type Part = { s: string; hit: boolean };

const ws = /\s/;
/** 견줄 검색어 — 앞뒤 공백을 떼고 이어진 공백은 하나로(글 쪽도 공백이 이어진 곳은 하나로 보고 견준다) */
const keyOf = (q: string) => Array.from(q.trim().replace(/\s+/g, ' ')).map(fold);

/** f 의 i 자리에서 k 가 시작하면 끝 자리(공백 한 칸은 이어진 공백 전부와 맞음), 아니면 -1 */
function matchAt(f: string[], i: number, k: string[]): number {
  let a = i;
  for (const c of k) {
    if (c === ' ') {
      if (a >= f.length || !ws.test(f[a])) return -1;
      while (a < f.length && ws.test(f[a])) a++;
    } else {
      if (f[a] !== c) return -1;
      a++;
    }
  }
  return a;
}

/** text 에서 q 와 같은 글(대소문자 무시 · 이어진 공백은 하나)을 찾아 맞은 곳 · 아닌 곳으로 나눈다 — 글자 그대로 나누므로 HTML 로 넣을 일이 없고, 이모지(두 칸 글자)도 쪼개지 않는다. */
export function highlight(text: string, q: string): Part[] {
  const t = Array.from(text);
  const k = keyOf(q);
  if (k.length === 0 || t.length === 0) return [{ s: text, hit: false }];
  const f = t.map(fold);
  const out: Part[] = [];
  let from = 0;
  let i = 0;
  while (i < f.length) {
    const end = matchAt(f, i, k);
    if (end > i) {
      if (i > from) out.push({ s: t.slice(from, i).join(''), hit: false });
      out.push({ s: t.slice(i, end).join(''), hit: true });
      i = end;
      from = i;
    } else {
      i++;
    }
  }
  if (from < t.length) out.push({ s: t.slice(from).join(''), hit: false });
  return out.length ? out : [{ s: text, hit: false }];
}

/** 내용의 발췌 — 줄바꿈 · 이어진 공백은 공백 하나로 줄이고, q 가 처음 나오는 곳 20자 앞부터 100자까지. 없으면 처음부터. 잘린 쪽은 「…」. */
export function excerpt(content: string, q: string, len = 100, lead = 20): string {
  const t = Array.from(content.replace(/\s+/g, ' ').trim());
  const k = keyOf(q);
  const f = t.map(fold);
  let at = -1;
  for (let i = 0; k.length > 0 && i < f.length; i++) {
    if (matchAt(f, i, k) > i) {
      at = i;
      break;
    }
  }
  const start = Math.max(0, at - lead);
  const end = Math.min(t.length, start + len);
  return `${start > 0 ? '…' : ''}${t.slice(start, end).join('')}${end < t.length ? '…' : ''}`;
}

/** 입력 칸에 둘 수 있는 글 — 50자 넘는 것은 잘라 낸다. */
export const clampQuery = (s: string) => cutChars(s, SEARCH_MAX);
export const tooLong = (s: string) => countChars(s.trim()) > SEARCH_MAX;
