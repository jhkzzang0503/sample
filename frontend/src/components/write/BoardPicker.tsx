import { Lock } from 'lucide-react';
import type { Board } from '@/api';
import { boardDot } from '@/lib/board';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';

type Props = {
  boards: Board[] | null;
  boardError: string;
  onRetry: () => void;
  boardId: number | null;
  onPick: (id: number) => void;
  /** 주소로 들어왔지만 쓸 수 없는 게시판 */
  blocked: Board | null;
  /** 고치기 — 옮길 게시판을 직접 골라야 하는가 */
  mustPick: boolean;
  postBoardName: string;
};

/** 글쓰기의 「어디에 쓸까요?」 */
export function BoardPicker({ boards, boardError, onRetry, boardId, onPick, blocked, mustPick, postBoardName }: Props) {
  return (
    <div className="flex flex-col gap-2">
      <span className="text-sm font-bold" id="board-label">
        어디에 쓸까요?
      </span>
      {boardError ? (
        <div className="flex flex-wrap items-center gap-3 text-danger">
          <span className="min-w-0 break-words">{boardError}</span>
          <Button type="button" variant="outline" size="sm" onClick={onRetry}>
            다시 시도
          </Button>
        </div>
      ) : (
        <div role="group" aria-labelledby="board-label" className="flex flex-wrap gap-2">
          {boards === null && <span className="text-sm text-ink-mute">게시판을 불러오는 중…</span>}
          {boards?.map((b) =>
            b.writable ? (
              <button
                key={b.id}
                type="button"
                aria-pressed={b.id === boardId}
                onClick={() => onPick(b.id)}
                className={cn(
                  'inline-flex h-11 items-center gap-2 rounded-full border-[1.5px] px-[18px] text-[15px] font-bold',
                  b.id === boardId ? 'border-accent bg-accent/[0.08]' : 'border-ink/12 bg-surface hover:bg-surface/70',
                )}
              >
                <span aria-hidden="true" className="size-2 rounded-full" style={{ background: boardDot(b.name) }} />
                {b.name}
              </button>
            ) : (
              <button
                key={b.id}
                type="button"
                disabled
                title="관리자만 쓸 수 있습니다"
                className="inline-flex h-11 cursor-not-allowed items-center gap-2 rounded-full border-[1.5px] border-ink/10 bg-ink/[0.03] px-[18px] text-[15px] font-bold opacity-50"
              >
                <Lock size={15} aria-hidden="true" />
                {b.name} · 관리자만
              </button>
            ),
          )}
        </div>
      )}
      {blocked && (
        <p role="status" className="text-[13px] font-bold text-warn">
          「{blocked.name}」 게시판에는 글을 쓸 수 없어요{blocked.adminOnly ? ' (관리자만 쓸 수 있어요)' : ''}. 올릴 게시판을 직접 골라 주세요.
        </p>
      )}
      {mustPick && (
        <p role="status" className="text-[13px] font-bold text-warn">
          이 글은 지금 「{postBoardName}」 게시판에 있어요. 지금은 그곳에 쓸 수 없어서, 저장하려면 옮길 게시판을 직접 골라 주세요.
        </p>
      )}
    </div>
  );
}
