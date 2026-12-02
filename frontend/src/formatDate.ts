/**
 * 글 목록 작성일을 읽기 쉽게 (#50).
 * 오늘 → 「13:05」 · 올해 → 「12-01」 · 그 전 → 「2025-11-30」. full 은 마우스를 올렸을 때 보이는 전체 일시.
 * createdAt 은 서버의 LocalDateTime 문자열(「2026-12-01T13:05:12」)이라 시간대 변환 없이 글자로 비교한다.
 */
const pad = (n: number) => String(n).padStart(2, '0');

export function formatDate(iso: string | null | undefined, now: Date = new Date()): { short: string; full: string } {
  if (!iso) return { short: '', full: '' };
  const [day, time = ''] = iso.split('T');
  const hm = time.slice(0, 5);
  const full = hm ? `${day} ${hm}` : day;
  const today = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
  if (day === today) return { short: hm || day, full };
  if (day.slice(0, 4) === String(now.getFullYear())) return { short: day.slice(5), full };
  return { short: day, full };
}
