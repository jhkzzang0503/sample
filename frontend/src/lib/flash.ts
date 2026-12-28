import { useSyncExternalStore } from 'react';

// 화면을 옮긴 뒤에도 보이는 짧은 안내 한 줄 (#1243) — 예: 지우려던 글이 없어 목록으로 옮겼을 때. Layout 이 띄운다.
let message = '';
let timer: number | undefined;
const listeners = new Set<() => void>();
const emit = () => listeners.forEach((l) => l());

export function setFlash(text: string) {
  message = text;
  emit();
  window.clearTimeout(timer);
  timer = window.setTimeout(() => {
    message = '';
    emit();
  }, 3500);
}

export const useFlash = () =>
  useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => {
        listeners.delete(l);
      };
    },
    () => message,
  );
