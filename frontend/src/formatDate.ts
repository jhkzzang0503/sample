/**
 * 글 목록 작성일을 읽기 쉽게 (#50).
 * 오늘 → 「13:05」 · 어제 → 「어제 13:05」(#374) · 올해 → 「12-01」 · 그 전 → 「2025-11-30」. full 은 마우스를 올렸을 때 보이는 전체 일시.
 * createdAt 은 서버(서울)의 LocalDateTime 문자열(「2026-12-01T13:05:12」)이라 시간대 변환 없이 글자로 비교한다.
 */
// 서버 시각은 서울 기준이다 (#1243) — 「오늘」 · 「어제」 · 「올해」 와 「n분 전」 도 이 PC 의 시간대가 아니라 서울 기준으로 센다.
const SEOUL = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Seoul', year: 'numeric', month: '2-digit', day: '2-digit' });
/** 서울 기준의 그날 「2026-12-27」 */
export const seoulDay = (d: Date) => SEOUL.format(d);

export function formatDate(iso: string | null | undefined, now: Date = new Date()): { short: string; full: string } {
  if (!iso) return { short: '', full: '' };
  const [day, time = ''] = iso.split('T');
  const hm = time.slice(0, 5);
  const full = hm ? `${day} ${hm}` : day;
  const today = seoulDay(now);
  if (day === today) return { short: hm || day, full };
  const yesterday = seoulDay(new Date(now.getTime() - 24 * 3600 * 1000)); // 한국은 서머타임이 없어 하루는 늘 24시간
  if (day === yesterday) return { short: hm ? `어제 ${hm}` : '어제', full };
  if (day.slice(0, 4) === today.slice(0, 4)) return { short: day.slice(5), full };
  return { short: day, full };
}

/**
 * 댓글 시간 (#1117 · 시안의 「n분 전」) — 방금(1분 안) · n분 전 · n시간 전 · 하루가 넘으면 기존 날짜(formatDate 의 short).
 * createdAt 은 시간대 없는 서버(서울) 시각이다. 앞선 시각(시계 차이)은 「방금」.
 */
export function formatAgo(iso: string | null | undefined, now: Date = new Date()): string {
  if (!iso) return '';
  // 시간대가 없는 서버 시각은 서울 시각으로 읽는다
  const t = Date.parse(/(?:[zZ]|[+-]\d{2}:?\d{2})$/.test(iso) ? iso : `${iso}+09:00`);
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
  const [day, time = ''] = iso.split('T');
  const [y, m, d] = day.split('-').map(Number);
  const md = `${m}월 ${d}일`;
  return `${y === Number(seoulDay(now).slice(0, 4)) ? '' : `${y}년 `}${md}${time ? ` ${time.slice(0, 5)}` : ''}`;
}
