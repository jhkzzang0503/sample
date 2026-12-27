import { KeyboardEvent, MouseEvent, RefObject, useEffect, useRef } from 'react';

/**
 * 확인 창 · 신고 창이 같이 쓰는 초점 · 닫기 (#1251). 열리면 first 에 초점이 가고, Tab 은 창 안에서만 돌고,
 * Esc 나 바깥을 누르면 닫히며(busy 인 동안은 닫히지 않는다), 닫으면 열었던 곳으로 초점이 돌아간다.
 * 단추 · 칸이 잠겨 초점을 잃으면 창이 대신 받는다 — 보내는 중에도 실패 뒤에도 Esc · Tab 이 듣는다.
 * backdrop 은 창 뒤 어두운 바탕에, panel 은 창(role="dialog")에 펼쳐 붙인다.
 */
export function useDialog(options: { busy: () => boolean; onClose: () => void; first: RefObject<HTMLElement | null> }) {
  const ref = useRef<HTMLDivElement>(null);
  const latest = useRef(options);
  latest.current = options;

  useEffect(() => {
    const before = document.activeElement as HTMLElement | null;
    latest.current.first.current?.focus();
    return () => before?.focus?.();
  }, []);

  useEffect(() => {
    const now = document.activeElement;
    if (!ref.current?.contains(now) || now?.matches(':disabled')) ref.current?.focus();
  });

  const onKeyDown = (e: KeyboardEvent) => {
    if (e.key === 'Escape') {
      e.stopPropagation();
      if (!e.nativeEvent.isComposing && !latest.current.busy()) latest.current.onClose(); // 한글 조합 중의 Esc 는 조합을 거두는 것
    } else if (e.key === 'Tab') {
      const items = Array.from(ref.current?.querySelectorAll<HTMLElement>('button:not([disabled]), textarea:not([disabled])') ?? []);
      if (items.length === 0) {
        e.preventDefault(); // 보내는 중에는 갈 곳이 없다 — 초점은 창에 그대로 둔다
        return;
      }
      const first = items[0];
      const last = items[items.length - 1];
      if (e.shiftKey && (document.activeElement === first || document.activeElement === ref.current)) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && document.activeElement === last) {
        e.preventDefault();
        first.focus();
      }
    }
  };

  const onMouseDown = (e: MouseEvent) => {
    if (e.target !== e.currentTarget) return;
    e.preventDefault(); // 바탕을 눌러 초점이 뒤 화면으로 빠지지 않게
    if (!latest.current.busy()) latest.current.onClose();
  };

  return { backdrop: { onMouseDown }, panel: { ref, tabIndex: -1, onKeyDown } };
}
