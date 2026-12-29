// 테마 바꾸기 · 기억 (#1129) — 첫 화면(public/theme.js)은 e2e/theme.test.mjs 가 본다.
// build.test.mjs 가 이 낱말이 운영 스타일에 없는지 본다: [--test-canary:1129]
import { beforeEach, describe, expect, it, vi } from 'vitest';

let deviceChange: (e: { matches: boolean }) => void;

/** 기기 설정을 흉내 내고 모듈을 새로 읽는다 */
async function load() {
  vi.resetModules();
  vi.stubGlobal('matchMedia', () => ({ matches: false, addEventListener: (_: string, f: typeof deviceChange) => (deviceChange = f) }));
  document.documentElement.dataset.theme = 'light';
  return import('./theme');
}
const theme = () => document.documentElement.dataset.theme;

describe('테마', () => {
  beforeEach(() => {
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
    localStorage.clear();
  });

  it('누르면 바뀌고 그 값을 기억한다', async () => {
    const { toggleTheme } = await load();
    toggleTheme();
    expect(theme()).toBe('dark');
    expect(localStorage.getItem('theme')).toBe('dark');
    toggleTheme();
    expect(theme()).toBe('light');
    expect(localStorage.getItem('theme')).toBe('light');
  });

  it('고른 적이 없으면 기기 설정이 바뀔 때 따라가고 저장하지는 않는다', async () => {
    await load();
    deviceChange({ matches: true });
    expect(theme()).toBe('dark');
    expect(localStorage.getItem('theme')).toBeNull();
  });

  it('고른 값이 있으면 기기 설정이 바뀌어도 그대로다', async () => {
    const { toggleTheme } = await load();
    toggleTheme();
    deviceChange({ matches: false });
    expect(theme()).toBe('dark');
  });

  it('저장이 막혀도 바뀌고 이 화면에서는 고른 값을 지킨다', async () => {
    const blocked = () => {
      throw new Error('blocked');
    };
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(blocked);
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(blocked);
    const { toggleTheme } = await load();
    toggleTheme();
    deviceChange({ matches: false });
    expect(theme()).toBe('dark');
  });
});
