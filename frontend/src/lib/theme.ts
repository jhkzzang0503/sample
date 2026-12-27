import { useSyncExternalStore } from 'react';

/** 화면 테마 (#1129) — 첫 값은 public/theme.js 가 <html data-theme> 에 적는다. 사람이 누를 때만 기억하고, 고른 적이 없으면 기기 설정을 따른다. */
export type Theme = 'light' | 'dark';

const KEY = 'theme';
const listeners = new Set<() => void>();
let chosen: Theme | null = null; // 저장이 막혀도 이 화면에서는 고른 값을 지킨다

const isTheme = (v: unknown): v is Theme => v === 'light' || v === 'dark';
const current = (): Theme => (document.documentElement.dataset.theme === 'dark' ? 'dark' : 'light');

function stored(): Theme | null {
  try {
    const v = localStorage.getItem(KEY);
    return isTheme(v) ? v : null;
  } catch {
    return null;
  }
}

function apply(theme: Theme) {
  const root = document.documentElement;
  // 바꾸는 순간의 transition 은 끈다 — 줄마다 따로 늦게 바뀌어 깜빡여 보인다
  root.classList.add('theme-switching');
  root.dataset.theme = theme;
  requestAnimationFrame(() => requestAnimationFrame(() => root.classList.remove('theme-switching')));
  listeners.forEach((f) => f());
}

window.matchMedia?.('(prefers-color-scheme: dark)').addEventListener('change', (e) => {
  if (!(stored() ?? chosen)) apply(e.matches ? 'dark' : 'light');
});
// 다른 탭에서 바꾼 것을 따른다
window.addEventListener('storage', (e) => {
  if (e.key === KEY && isTheme(e.newValue)) apply(e.newValue);
});

export function toggleTheme() {
  chosen = current() === 'dark' ? 'light' : 'dark';
  try {
    localStorage.setItem(KEY, chosen);
  } catch {
    /* 저장이 막혀도 바꾸기는 한다 */
  }
  apply(chosen);
}

const subscribe = (f: () => void) => {
  listeners.add(f);
  return () => {
    listeners.delete(f);
  };
};

export const useTheme = () => useSyncExternalStore(subscribe, current);
