import { useEffect, useRef } from 'react';

/**
 * 확인 창 — 글 지우기 (#1115). 키보드로 쓸 수 있다: 열리면 「그대로 두기」에 초점이 가고, Tab 은 창 안에서만 돌고,
 * Esc 나 바깥을 누르면 닫히며, 닫으면 눌렀던 곳으로 초점이 돌아간다. 처리 중에는 닫거나 다시 누를 수 없다.
 */
export function ConfirmDialog(props: {
  title: string;
  text: string;
  cancelLabel: string;
  okLabel: string;
  busy?: boolean;
  /** 처리가 안 됐을 때의 안내 — 창 안에 보이고 창은 닫을 수 있다 (#1243 · 서버가 응답하지 않을 때) */
  error?: string;
  onCancel: () => void;
  onOk: () => void;
}) {
  const { title, text, cancelLabel, okLabel, busy = false, error = '', onCancel, onOk } = props;
  const cancelRef = useRef<HTMLButtonElement>(null);
  const okRef = useRef<HTMLButtonElement>(null);
  const latest = useRef({ busy, onCancel });
  latest.current = { busy, onCancel };
  useEffect(() => {
    const before = document.activeElement as HTMLElement | null;
    cancelRef.current?.focus();
    return () => before?.focus?.();
  }, []);
  const onKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'Escape') {
      e.stopPropagation();
      if (!latest.current.busy) latest.current.onCancel();
    } else if (e.key === 'Tab') {
      const first = cancelRef.current;
      const last = okRef.current;
      if (!first || !last) return;
      if (e.shiftKey && document.activeElement === first) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && document.activeElement === last) {
        e.preventDefault();
        first.focus();
      }
    }
  };
  return (
    <div
      className="fixed inset-0 z-30 flex items-center justify-center bg-ink/45 p-5"
      onMouseDown={(e) => e.target === e.currentTarget && !busy && onCancel()}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="confirm-title"
        aria-describedby="confirm-text"
        onKeyDown={onKeyDown}
        className="pop flex w-full max-w-[360px] flex-col gap-2.5 rounded-3xl bg-white p-7"
      >
        <h2 id="confirm-title" className="text-xl font-black">{title}</h2>
        <p id="confirm-text" className="text-[15px] leading-relaxed text-ink-sub">{text}</p>
        {error && <p role="alert" className="break-words text-sm text-danger">{error}</p>}
        <div className="mt-2.5 flex gap-2.5">
          <button
            ref={cancelRef}
            type="button"
            disabled={busy}
            onClick={onCancel}
            className="h-[50px] flex-1 rounded-[14px] border-[1.5px] border-ink/10 bg-white font-bold disabled:opacity-50"
          >
            {cancelLabel}
          </button>
          <button
            ref={okRef}
            type="button"
            disabled={busy}
            onClick={onOk}
            className="h-[50px] flex-1 rounded-[14px] bg-[#d92d3c] font-extrabold text-white disabled:opacity-50"
          >
            {okLabel}
          </button>
        </div>
      </div>
    </div>
  );
}
