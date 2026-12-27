// 시각 보이기 시험 (#1300) — 서버가 보낸 UTC 순간이 서울 시각으로 보이고, 하루 · 해의 경계가 서울 기준이다.
// 보는 PC 의 시간대와 무관해야 하므로 시험 과정의 시간대를 서울이 아닌 곳으로 바꿔 놓고 돌린다.
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { formatAgo, formatDate, formatLong, isSeoulToday, seoulHour } from './formatDate';

const at = (iso: string) => new Date(iso);

beforeAll(() => {
  vi.stubEnv('TZ', 'America/New_York');
});
afterAll(() => {
  vi.unstubAllEnvs();
});

describe('보는 PC 의 시간대', () => {
  it('시험이 서울이 아닌 시간대에서 돈다 — 서울 09:00 이 이 PC 에서는 9시가 아니다', () => {
    expect(at('2026-12-24T00:00:00Z').getHours()).not.toBe(9);
    expect(seoulHour(at('2026-12-24T00:00:00Z'))).toBe(9);
  });
});

// 경계 여섯 — [서울 시각 설명, 그 순간(UTC), 서울 날짜, 서울 시:분, 「n월 n일」]
const EDGES: [string, string, string, string, string][] = [
  ['서울 23:59:59', '2026-12-23T14:59:59.999999Z', '2026-12-23', '23:59', '12월 23일'],
  ['서울 00:00:00', '2026-12-23T15:00:00Z', '2026-12-24', '00:00', '12월 24일'],
  ['서울 08:59', '2026-12-23T23:59:00.123456Z', '2026-12-24', '08:59', '12월 24일'],
  ['서울 09:00', '2026-12-24T00:00:00Z', '2026-12-24', '09:00', '12월 24일'],
  ['월요일 0시', '2026-12-27T15:00:00Z', '2026-12-28', '00:00', '12월 28일'],
  ['1월 1일 0시', '2026-12-31T15:00:00Z', '2027-01-01', '00:00', '1월 1일'],
];

describe.each(EDGES)('%s 에 쓴 글', (_name, iso, day, hm, md) => {
  const sameDay = at(`${day}T23:59:59+09:00`); // 서울의 같은 날 끝
  const nextDay = new Date(sameDay.getTime() + 1000); // 서울의 다음 날 0시
  const twoDaysLater = new Date(nextDay.getTime() + 24 * 3600 * 1000);

  it('같은 날에는 서울 시:분 · 전체 일시도 서울 시각', () => {
    expect(formatDate(iso, sameDay)).toEqual({ short: hm, full: `${day} ${hm}` });
    expect(isSeoulToday(iso, sameDay)).toBe(true);
  });
  it('서울 자정이 지나면 「어제」 · 알림은 「이전」', () => {
    expect(formatDate(iso, nextDay).short).toBe(`어제 ${hm}`);
    expect(isSeoulToday(iso, nextDay)).toBe(false);
  });
  it('이틀 뒤에는 날짜 — 올해면 월-일, 해가 바뀌었으면 연도까지', () => {
    const seoulYear = new Date(twoDaysLater.getTime() + 9 * 3600 * 1000).getUTCFullYear(); // 이틀 뒤 서울의 연도
    const sameYear = Number(day.slice(0, 4)) === seoulYear;
    expect(formatDate(iso, twoDaysLater).short).toBe(sameYear ? day.slice(5) : day);
  });
  it('글 상세의 날짜도 서울 날짜', () => {
    expect(formatLong(iso, sameDay)).toBe(`${md} ${hm}`);
  });
});

describe('해의 경계', () => {
  it('서울 12월 31일 23:59 의 글은 1월 1일 0시에 「어제」이고 상세에는 작년 연도가 붙는다', () => {
    const now = at('2026-12-31T15:00:00Z'); // 서울 2027-01-01 00:00
    expect(formatDate('2026-12-31T14:59:59Z', now).short).toBe('어제 23:59');
    expect(formatLong('2026-12-31T14:59:59Z', now)).toBe('2026년 12월 31일 23:59');
  });
  it('서울 1월 1일 0시의 글은 UTC 로는 작년이어도 올해 글이다', () => {
    const now = at('2027-01-01T03:00:00Z'); // 서울 2027-01-01 12:00
    expect(formatDate('2026-12-31T15:00:00Z', now).short).toBe('00:00');
    expect(formatLong('2026-12-31T15:00:00Z', now)).toBe('1월 1일 00:00');
    expect(formatDate('2026-12-31T15:00:00Z', at('2027-01-05T03:00:00Z')).short).toBe('01-01');
    expect(formatDate('2026-12-31T14:59:59Z', at('2027-01-05T03:00:00Z')).short).toBe('2026-12-31');
  });
});

describe('n분 전 · 시간대 없는 글자 · 빈 값', () => {
  it('n분 전은 순간의 차이라 자정과 무관하다', () => {
    const now = at('2026-12-23T15:10:00Z'); // 서울 00:10
    expect(formatAgo('2026-12-23T15:09:30Z', now)).toBe('방금');
    expect(formatAgo('2026-12-23T14:40:00Z', now)).toBe('30분 전');
    expect(formatAgo('2026-12-23T05:10:00Z', now)).toBe('10시간 전');
    expect(formatAgo('2026-12-22T15:05:00Z', now)).toBe('어제 00:05'); // 24시간이 넘으면 날짜로
  });
  it('시간대 표시가 없는 옛 응답은 서울 시각으로 읽는다', () => {
    const now = at('2026-12-24T03:00:00Z'); // 서울 12:00
    expect(formatDate('2026-12-24T08:59:12', now)).toEqual({ short: '08:59', full: '2026-12-24 08:59' });
    expect(formatDate('2026-12-24T08:59:12+09:00', now).short).toBe('08:59');
    expect(isSeoulToday('2026-12-24T00:00:00', now)).toBe(true);
  });
  it('빈 값 · 읽지 못하는 글자는 깨지지 않는다', () => {
    expect(formatDate(null)).toEqual({ short: '', full: '' });
    expect(formatAgo(undefined)).toBe('');
    expect(formatLong('')).toBe('');
    expect(formatDate('모름').short).toBe('모름');
    expect(isSeoulToday('모름')).toBe(false);
  });
});
