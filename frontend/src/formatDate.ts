/**
 * 시각 보이기 (#50 · #1300) — 서버는 시각을 UTC 순간으로 보낸다(「2026-12-27T04:05:06.123456Z」). 화면에서만 서울 시각으로 바꿔 보인다.
 * 「오늘」 · 「어제」 · 「올해」 · 인사말의 시(時)는 보는 PC 의 시간대가 아니라 서울 기준이다. 시각 글자는 여기서만 읽는다 — 다른 곳에서 글자를 잘라 쓰지 않는다.
 */
const SEOUL = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Seoul',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
});

/** 서울 시계로 본 그 순간 — day 「2026-12-27」 · hm 「13:05」 */
function seoul(ms: number): { day: string; hm: string; year: number; month: number; date: number; hour: number } {
  const p: Record<string, string> = {};
  for (const { type, value } of SEOUL.formatToParts(new Date(ms))) p[type] = value;
  return { day: `${p.year}-${p.month}-${p.day}`, hm: `${p.hour}:${p.minute}`, year: Number(p.year), month: Number(p.month), date: Number(p.day), hour: Number(p.hour) };
}

/**
 * 시각 글자를 순간(밀리초)으로 — 읽지 못하면 NaN.
 * 시간대 표시(Z · +09:00)가 있으면 그대로, 없으면 서울 시각으로 읽는다(서버를 바꾸기 전의 응답이 그 모양이다).
 */
function parse(iso: string): number {
  const cut = iso.replace(/(\.\d{3})\d+/, '$1'); // 소수 자리는 밀리초까지만 — 그 뒤는 브라우저마다 읽는 법이 다르다
  return Date.parse(/(?:[zZ]|[+-]\d{2}:?\d{2})$/.test(cut) ? cut : `${cut}+09:00`);
}

/**
 * 글 목록 작성일을 읽기 쉽게 (#50).
 * 오늘 → 「13:05」 · 어제 → 「어제 13:05」(#374) · 올해 → 「12-01」 · 그 전 → 「2025-11-30」. full 은 마우스를 올렸을 때 보이는 전체 일시.
 */
export function formatDate(iso: string | null | undefined, now: Date = new Date()): { short: string; full: string } {
  if (!iso) return { short: '', full: '' };
  const t = parse(iso);
  if (Number.isNaN(t)) return { short: iso, full: iso };
  const { day, hm } = seoul(t);
  const full = `${day} ${hm}`;
  const today = seoul(now.getTime()).day;
  if (day === today) return { short: hm, full };
  const yesterday = seoul(now.getTime() - 24 * 3600 * 1000).day; // 한국은 서머타임이 없어 하루는 늘 24시간
  if (day === yesterday) return { short: `어제 ${hm}`, full };
  if (day.slice(0, 4) === today.slice(0, 4)) return { short: day.slice(5), full };
  return { short: day, full };
}

/**
 * 댓글 시간 (#1117 · 시안의 「n분 전」) — 방금(1분 안) · n분 전 · n시간 전 · 하루가 넘으면 기존 날짜(formatDate 의 short).
 * 앞선 시각(시계 차이)은 「방금」.
 */
export function formatAgo(iso: string | null | undefined, now: Date = new Date()): string {
  if (!iso) return '';
  const t = parse(iso);
  if (Number.isNaN(t)) return formatDate(iso, now).short;
  const min = Math.floor((now.getTime() - t) / 60000);
  if (min < 1) return '방금';
  if (min < 60) return `${min}분 전`;
  if (min < 60 * 24) return `${Math.floor(min / 60)}시간 전`;
  return formatDate(iso, now).short;
}

/** 글 상세의 날짜 — 「12월 22일 11:40」 · 올해가 아니면 연도를 붙인다 (#1115). */
export function formatLong(iso: string | null | undefined, now: Date = new Date()): string {
  if (!iso) return '';
  const t = parse(iso);
  if (Number.isNaN(t)) return iso;
  const s = seoul(t);
  return `${s.year === seoul(now.getTime()).year ? '' : `${s.year}년 `}${s.month}월 ${s.date}일 ${s.hm}`;
}

/** 그 시각이 서울 기준으로 오늘인가 — 알림의 「오늘 / 이전」 묶음. */
export function isSeoulToday(iso: string, now: Date = new Date()): boolean {
  const t = parse(iso);
  return !Number.isNaN(t) && seoul(t).day === seoul(now.getTime()).day;
}

/** 지금 서울이 몇 시인가(0~23) — 홈의 인사말. */
export function seoulHour(now: Date = new Date()): number {
  return seoul(now.getTime()).hour;
}
