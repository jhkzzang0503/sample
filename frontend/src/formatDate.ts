/**
 * 글 목록 작성일을 읽기 쉽게 (#50).
 * 오늘 → 「13:05」 · 어제 → 「어제 13:05」(#374) · 올해 → 「12-01」 · 그 전 → 「2025-11-30」. full 은 마우스를 올렸을 때 보이는 전체 일시.
 * createdAt 은 서버의 LocalDateTime 문자열(「2026-12-01T13:05:12」)이라 시간대 변환 없이 글자로 비교한다.
 */
const pad = (n: number) => String(n).padStart(2, '0');
const ymd = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;

export function formatDate(iso: string | null | undefined, now: Date = new Date()): { short: string; full: string } {
  if (!iso) return { short: '', full: '' };
  const [day, time = ''] = iso.split('T');
  const hm = time.slice(0, 5);
  const full = hm ? `${day} ${hm}` : day;
  if (day === ymd(now)) return { short: hm || day, full };
  const yesterday = ymd(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1));
  if (day === yesterday) return { short: hm ? `어제 ${hm}` : '어제', full };
  if (day.slice(0, 4) === String(now.getFullYear())) return { short: day.slice(5), full };
  return { short: day, full };
}

/**
 * 댓글 시간 (#1117 · 시안의 「n분 전」) — 방금(1분 안) · n분 전 · n시간 전 · 하루가 넘으면 기존 날짜(formatDate 의 short).
 * createdAt 은 시간대 없는 서버 시각이라 이 PC 의 시각으로 읽는다. 앞선 시각(시계 차이)은 「방금」.
 */
export function formatAgo(iso: string | null | undefined, now: Date = new Date()): string {
  if (!iso) return '';
  const t = new Date(iso).getTime();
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
  return `${y === now.getFullYear() ? '' : `${y}년 `}${md}${time ? ` ${time.slice(0, 5)}` : ''}`;
}
