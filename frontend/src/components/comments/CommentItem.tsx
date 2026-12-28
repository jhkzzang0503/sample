import type { Comment, CommentLikeState } from '@/api';
import { formatAgo, formatDate } from '@/formatDate';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { CommentLikeButton } from '@/components/CommentLikeButton';
import { clamp, enter, grad } from './shared';

const textBtn = 'h-9 rounded-[10px] px-2.5 text-[13px] font-bold text-ink-sub hover:bg-ink/5';

type Props = {
  c: Comment;
  best: boolean;
  /** 방금 남긴 줄 */
  fresh: boolean;
  list: Comment[] | null;
  say: (text: string) => void;
  onLikeTouch: (id: number, res?: CommentLikeState) => void;
  onTimeout: () => void;
  onToggleReply: () => void;
  onDelete: () => void;
  onReport: () => void;
  replyOpen: boolean;
  replyDraft: string;
  replyError: string;
  sending: boolean;
  onReplyChange: (text: string) => void;
  onReplySend: () => void;
};

/** 댓글 한 줄과 그 아래의 답글 칸. 상태는 Comments 가 들고 있다 — 칸을 닫거나 줄이 다시 그려져도 쓰던 글이 남는다. */
export function CommentItem({
  c,
  best,
  fresh,
  list,
  say,
  onLikeTouch,
  onTimeout,
  onToggleReply,
  onDelete,
  onReport,
  replyOpen,
  replyDraft,
  replyError,
  sending,
  onReplyChange,
  onReplySend,
}: Props) {
  const reply = c.parentId !== null;
  return (
    <div
      className={cn(
        'flex gap-2.5 rounded-[18px]',
        best ? 'bg-[linear-gradient(135deg,rgba(255,154,60,0.08),rgba(255,92,138,0.08))] p-3.5' : 'py-1',
        fresh && 'pop',
        reply && 'ml-9 xs:ml-12',
      )}
    >
      {c.deleted ? (
        <span aria-hidden="true" className="inline-flex size-[38px] shrink-0 rounded-full bg-ink/5" />
      ) : (
        <Avatar name={c.author} photo={c.authorPhoto} className="size-[38px] text-sm" />
      )}
      <div className="flex min-w-0 flex-1 flex-col gap-1">
        {c.deleted ? (
          <p className="py-1.5 text-[15px] text-ink-mute">삭제된 댓글입니다</p>
        ) : (
          <>
            <div className="flex flex-wrap items-center gap-1.5 text-sm">
              {/* 긴 닉네임이 휴대폰 화면을 옆으로 밀지 않게 줄인 폭 안에서 꺾는다 (#1457) */}
              <b className="min-w-0 break-words">{c.author}</b>
              {c.postAuthor && <span className="rounded-md bg-[#e8f3ff] px-[7px] py-0.5 text-[11px] font-extrabold text-[#1b64da]">작성자</span>}
              {best && <span className="rounded-md bg-[linear-gradient(135deg,#ff9a3c,#ff5c8a)] px-[7px] py-0.5 text-[11px] font-extrabold text-white">베스트</span>}
              <span className="text-[13px] text-ink-mute" title={formatDate(c.createdAt).full}>
                {formatAgo(c.createdAt)}
              </span>
            </div>
            <p className="whitespace-pre-wrap break-words text-[15px] leading-[1.65] text-ink-body">{c.content}</p>
            <div className="-ml-2.5 flex gap-0.5">
              <CommentLikeButton commentId={c.id} liked={c.liked} count={c.likeCount} source={list} onNotice={say} onTouch={onLikeTouch} onTimeout={onTimeout} />
              {!reply && (
                <button type="button" className={textBtn} onClick={onToggleReply}>
                  답글
                </button>
              )}
              {c.mine ? (
                <button type="button" className={cn(textBtn, 'hover:text-bad')} onClick={onDelete}>
                  삭제
                </button>
              ) : (
                <button type="button" className={textBtn} aria-label={`${c.author}님의 댓글 신고`} onClick={onReport}>
                  신고
                </button>
              )}
            </div>
          </>
        )}
        {replyOpen && !c.deleted && (
          <>
            <div className="pop mt-1 flex gap-2">
              <label className="flex h-11 flex-1 items-center rounded-xl border-[1.5px] border-accent bg-surface px-3">
                <input
                  autoFocus
                  aria-label="답글 쓰기"
                  placeholder={`${c.author}님에게 답글`}
                  value={replyDraft}
                  onChange={(e) => onReplyChange(clamp(e.target.value))}
                  onKeyDown={enter(() => onReplySend())}
                  className="w-full min-w-0 scroll-mb-28 border-0 bg-transparent text-sm outline-none max-xs:text-base"
                />
              </label>
              <button
                type="button"
                disabled={!replyDraft.trim() || sending}
                onClick={() => onReplySend()}
                className={cn('h-11 rounded-xl px-3.5 text-sm font-extrabold text-white disabled:opacity-60', grad)}
              >
                답글
              </button>
            </div>
            {replyError && (
              <p role="alert" className="break-words text-sm text-danger">
                {replyError}
              </p>
            )}
          </>
        )}
      </div>
    </div>
  );
}
