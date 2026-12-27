// 화면(주소)마다 다른 배경 빛 — 값은 확정 시안 파일 그대로 (#1189).
// 시안: 게시판 Board · 글 상세 Post · 글쓰기 Write · 알림 Alerts · 내 정보 Me · 관리자 Admin · 검색 Search · 홈 Main · 휴대폰 Mobile.
// 값 하나: 색 c · 지름 s · 흐림 b · 진하기 o · 자리(가장자리에서의 거리) · 박자 d(시안의 animation-delay).
// 휴대폰(560px 미만)은 휴대폰 시안의 크기 · 흐림 · 자리를 쓰고(색 · 진하기는 그 화면 값), 움직임은 사람이 정한 대로 둔다.

export type Light = {
  c: string;
  s: number;
  b: number;
  o: number;
  pos: { l?: number | string; r?: number | string; t?: number | string; bt?: number | string };
  d?: number;
  /** false 면 휴대폰에서는 그리지 않는다(휴대폰 시안의 빛은 둘) */
  phone?: boolean;
};

const ACCENT = '#5b5bf7';
// 시안의 둘 — 우상 520 · 좌하 460 (게시판 · 글쓰기 · 알림 · 내 정보 · 관리자 · 검색이 같은 자리)
const pair = (c1: string, o1: number, o2: number, c2 = ACCENT): Light[] => [
  { c: c1, s: 520, b: 130, o: o1, pos: { r: -140, t: -160 } },
  { c: c2, s: 460, b: 130, o: o2, pos: { l: -140, t: 420 }, d: -6 },
];

export type GlowId = 'home' | 'board' | 'post' | 'write' | 'alerts' | 'me' | 'admin' | 'search';

export const GLOWS: Record<GlowId, Light[]> = {
  board: pair('#ffc53d', 0.4, 0.32),
  post: [
    { c: '#3182f6', s: 520, b: 130, o: 0.32, pos: { l: -160, t: -140 } },
    { c: '#ff8fb1', s: 460, b: 130, o: 0.3, pos: { r: -140, t: 520 }, d: -6 },
  ],
  write: pair('#a35bf7', 0.3, 0.26),
  alerts: pair('#ffb02e', 0.3, 0.26),
  me: pair('#ffb4c6', 0.3, 0.26),
  admin: pair('#8ec5ff', 0.3, 0.26),
  search: pair('#36d6c3', 0.3, 0.26),
  // 홈은 셋 — 밝은 화면의 진하기 0.42 (어두운 화면 0.32 는 #1129)
  home: [
    { c: ACCENT, s: 520, b: 120, o: 0.42, pos: { l: -120, t: -140 } },
    { c: '#ff8fb1', s: 460, b: 130, o: 0.42, pos: { r: -100, t: 260 }, d: -5 },
    { c: '#36d6c3', s: 420, b: 130, o: 0.42, pos: { l: '34%', bt: -160 }, d: -9, phone: false },
  ],
};

/** 휴대폰 시안의 빛 둘 — 크기 · 흐림 · 자리. 앞에서부터 차례로 맞춘다. */
export const PHONE: { s: number; b: number; pos: Light['pos'] }[] = [
  { s: 320, b: 90, pos: { l: -120, t: -120 } },
  { s: 280, b: 100, pos: { r: -120, t: 300 } },
];

/** 주소 끝의 `/` 를 뗀다 (`/write/` → `/write` · 맨 처음 `/` 는 그대로). */
export const trimSlash = (pathname: string) => (pathname.length > 1 ? pathname.replace(/\/+$/, '') : pathname);

/** 주소 → 화면의 빛. `/` 는 홈 · `/boards` 는 게시판 · 모르는 주소는 게시판 빛으로 둔다. */
export function glowIdFor(pathname: string): GlowId {
  const p = trimSlash(pathname);
  if (p === '/') return 'home';
  if (p === '/write' || /^\/posts\/[^/]+\/edit$/.test(p)) return 'write';
  if (/^\/posts\/[^/]+$/.test(p)) return 'post';
  if (p === '/alerts') return 'alerts';
  if (p === '/profile') return 'me';
  if (p === '/admin') return 'admin';
  if (p === '/search') return 'search';
  return 'board'; // /boards 와 없는 주소
}

const px = (v: number | string | undefined) => (v === undefined ? 'auto' : typeof v === 'number' ? `${v}px` : v);

/** 한 빛의 CSS 변수(styles.css 의 .glow). 휴대폰 값은 --m* . */
export function lightStyle(l: Light, i: number): Record<string, string> {
  const ph = PHONE[i];
  const pp = ph?.pos ?? l.pos;
  return {
    '--c': l.c,
    '--o': String(l.o),
    '--s': `${l.s}px`,
    '--b': `${l.b}px`,
    '--l': px(l.pos.l),
    '--r': px(l.pos.r),
    '--t': px(l.pos.t),
    '--bt': px(l.pos.bt),
    '--ms': `${ph?.s ?? l.s}px`,
    '--mb': `${ph?.b ?? l.b}px`,
    '--ml': px(pp.l),
    '--mr': px(pp.r),
    '--mt': px(pp.t),
    '--mbt': px(pp.bt),
    '--anim-delay': `${l.d ?? 0}s`,
  };
}
