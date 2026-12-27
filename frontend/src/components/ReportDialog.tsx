import { useEffect, useRef, useState } from 'react';
import { ApiError, REPORT_DETAIL_MAX, REPORT_REASONS, ReportReason } from '@/api';
import { cn } from '@/lib/utils';
import { cutChars } from '@/lib/text';
import { addRescue } from '@/lib/draft';

/** 서버가 「이미 신고함」 409 에 싣는 문구(ReportService.DUPLICATE 「이미 신고했습니다」)의 한 토막 */
const DUPLICATE_HINT = '이미 신고';

/**
 * 신고 창 (#1127) — 확정 시안의 「신고하기」. 사유 넷 중 하나를 고르기 전에는 「신고」가 잠겨 있고, 자세한 내용은 선택(200자).
 * 키보드로 쓸 수 있다(확인 창과 같은 방식): 열리면 창 안으로 초점이 가고, Tab 은 창 안에서만 돌고, Esc · 취소 · 바깥 누름으로 닫으며,
 * 닫으면 눌렀던 단추로 초점이 돌아가고, 열려 있는 동안 뒤 화면은 스크롤되지 않는다. 보내는 중에는 닫거나 다시 누를 수 없다.
 * 보내는 중에는 닫히지 않는다(Esc · 취소 · 바깥 누름 모두) — 결과(접수 · 이미 신고함 · 없어짐)가 오면 그때 닫고 안내한다.
 * 단추가 잠겨도 초점은 창에 남는다(창 자체가 초점을 받는다) — Esc · Tab 가두기가 보내는 중에도 실패 뒤에도 듣는다.
 * onSend 가 던진 오류가 「이미 신고함」 409 · 404(글 · 댓글이 없어짐)면 닫고 알린다 — 그 밖의 오류는 창 안에 문구로 보이고 창은 그대로 둔다.
 * 409 는 서버 문구로 가른다(#1295): 「이미 신고」가 든 것만 이미 신고함이고, 잠금 충돌 같은 그 밖의 409 는 신고가 저장되지 않은 것이라
 * 창과 쓰던 내용을 남긴다 — 서버의 ReportService.DUPLICATE 문구를 바꾸면 여기도 함께 바꾼다.
 * 자세한 내용의 200자는 코드포인트로 센다(이모지도 한 글자 · 서버와 같다).
 */
export function ReportDialog(props: {
  /** 「이수진님의 글」 · 「이수진님의 댓글」 */
  target: string;
  onSend: (reason: ReportReason, detail: string) => Promise<void>;
  onClose: () => void;
  /** 로그인이 끊겨(401) 맡겨 둔 내용으로 열 때 — 사유와 자세한 내용을 되살린다 (#1243) */
  saved?: { why: ReportReason; text: string };
  /** 로그인이 끊겨(401) 못 보냈다 — 쓰던 내용을 맡긴다. 다시 로그인하면 같은 자리에서 되살아난다 (#1243) */
  onLost?: (why: ReportReason, text: string) => void;
  /** 신고가 접수됐다 · 이미 신고한 것이었다 */
  onDone: (result: 'sent' | 'duplicate' | 'missing', message?: string) => void;
}) {
  const { target, onSend, onClose, onDone, saved, onLost } = props;
  const [why, setWhy] = useState<ReportReason | null>(saved?.why ?? null);
  const [text, setText] = useState(saved?.text ?? '');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const dialogRef = useRef<HTMLDivElement>(null);
  const firstRef = useRef<HTMLButtonElement>(null);
  const sending = useRef(false);
  const alive = useRef(true);
  const latest = useRef({ onClose, onDone, onLost, why, text });
  latest.current = { onClose, onDone, onLost, why, text };

  useEffect(() => {
    alive.current = true;
    // 로그인이 풀리면(어떤 요청의 401 이든) 쓰던 사유 · 내용을 맡긴다 (#1243)
    const unrescue = addRescue(() => {
      const l = latest.current;
      if (l.why) l.onLost?.(l.why, l.text);
    });
    const before = document.activeElement as HTMLElement | null;
    firstRef.current?.focus();
    const overflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden'; // 뒤 화면이 같이 움직이지 않게
    return () => {
      unrescue();
      alive.current = false;
      document.body.style.overflow = overflow;
      before?.focus?.();
    };
  }, []);

  const send = async () => {
    if (!why || sending.current) return;
    sending.current = true;
    setBusy(true);
    setError('');
    dialogRef.current?.focus(); // 곧 잠길 단추에서 초점이 빠져나가지 않게
    try {
      await onSend(why, text);
      latest.current.onDone('sent');
    } catch (e) {
      if (e instanceof ApiError && e.status === 409 && e.message.includes(DUPLICATE_HINT)) {
        latest.current.onDone('duplicate');
      } else if (e instanceof ApiError && e.status === 404) {
        latest.current.onDone('missing', e.message);
      } else if (alive.current) {
        setError(e instanceof Error ? e.message : '신고하지 못했어요. 잠시 뒤 다시 해 주세요');
      }
    } finally {
      sending.current = false;
      if (alive.current) {
        setBusy(false);
        dialogRef.current?.focus(); // 실패해서 창이 남을 때도 초점은 창 안에
      }
    }
  };

  const onKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'Escape') {
      e.stopPropagation();
      if (!sending.current) latest.current.onClose();
    } else if (e.key === 'Tab') {
      const items = Array.from(dialogRef.current?.querySelectorAll<HTMLElement>('button:not([disabled]), textarea:not([disabled])') ?? []);
      if (items.length === 0) {
        e.preventDefault(); // 보내는 중에는 갈 곳이 없다 — 초점은 창에 그대로 둔다
        return;
      }
      const first = items[0];
      const last = items[items.length - 1];
      if (e.shiftKey && (document.activeElement === first || document.activeElement === dialogRef.current)) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && document.activeElement === last) {
        e.preventDefault();
        first.focus();
      }
    }
  };

  return (
    <div className="fixed inset-0 z-30 flex items-center justify-center bg-ink/45 p-5" onMouseDown={(e) => e.target === e.currentTarget && !busy && onClose()}>
      <div
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby="report-title"
        aria-describedby="report-text"
        tabIndex={-1}
        onKeyDown={onKeyDown}
        className="pop flex max-h-full outline-none w-full max-w-[400px] flex-col gap-3 overflow-y-auto rounded-3xl bg-white p-[26px]"
      >
        <h2 id="report-title" className="text-xl font-black">
          신고하기
        </h2>
        <p id="report-text" className="break-words text-sm text-ink-sub">
          {target}을 운영팀이 살펴봐요. 누가 신고했는지는 알리지 않아요.
        </p>
        <div role="group" aria-label="신고 사유" className="flex flex-col gap-2">
          {REPORT_REASONS.map((r, i) => (
            <button
              key={r.code}
              ref={i === 0 ? firstRef : undefined}
              type="button"
              disabled={busy}
              aria-pressed={why === r.code}
              onClick={() => setWhy(r.code)}
              className={cn(
                'h-12 rounded-[14px] border-[1.5px] px-4 text-left text-[15px] font-bold disabled:opacity-60',
                why === r.code ? 'border-accent bg-accent/10' : 'border-ink/10 bg-white',
              )}
            >
              {r.label}
            </button>
          ))}
        </div>
        <textarea
          aria-label="자세한 내용"
          rows={2}
          value={text}
          disabled={busy}
          onChange={(e) => setText(cutChars(e.target.value, REPORT_DETAIL_MAX))}
          placeholder={`더 알려 줄 내용이 있으면 적어 주세요 (${REPORT_DETAIL_MAX}자)`}
          className="box-border w-full resize-none rounded-[14px] border-[1.5px] border-ink/10 px-3.5 py-3 text-[15px] max-xs:text-base"
        />
        {error && (
          <p role="alert" className="break-words text-sm text-danger">
            {error}
          </p>
        )}
        <div className="flex gap-2.5">
          <button type="button" disabled={busy} onClick={onClose} className="h-[50px] flex-1 rounded-[14px] border-[1.5px] border-ink/10 bg-white font-bold disabled:opacity-50">
            취소
          </button>
          <button
            type="button"
            disabled={!why || busy}
            onClick={send}
            className={cn('h-[50px] flex-1 rounded-[14px] font-extrabold', why && !busy ? 'bg-accent text-white' : 'bg-ink/10 text-ink-mute')}
          >
            신고
          </button>
        </div>
      </div>
    </div>
  );
}
