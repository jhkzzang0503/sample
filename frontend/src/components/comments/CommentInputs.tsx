import { useState } from 'react';
import { Send } from 'lucide-react';
import { COMMENT_MAX } from '@/api';
import { useAuth } from '@/lib/auth';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { LikeButton } from '@/components/LikeButton';
import { clamp, enter, grad, len } from './shared';

// 위 칸과 아래 입력줄은 같은 글(draft)을 담는다 — 글과 보내기는 Comments 가 들고 있다.
type Props = {
  draft: string;
  onChange: (text: string) => void;
  onSend: () => void;
  sending: boolean;
  /** 목록을 받기 전에는 쓸 수 없다 */
  disabled: boolean;
};

/** 댓글 목록 위의 입력 칸 */
export function CommentForm({ draft, onChange, onSend, sending, disabled, error }: Props & { error: string }) {
  const { member } = useAuth();
  const [focus, setFocus] = useState(false);
  const hasDraft = draft.trim().length > 0;
  const me = member?.nickname ?? '';
  return (
    <>
      <div className="flex items-start gap-2.5">
        <Avatar name={me || '?'} photo={member?.photo} className="size-10 text-[15px]" />
        <div
          className={cn(
            'flex min-w-0 flex-1 flex-col gap-2 rounded-[18px] border-[1.5px] bg-surface px-3.5 py-3 transition-all duration-200',
            focus ? 'border-accent shadow-[0_0_0_4px_rgba(91,91,247,0.13)]' : 'border-ink/10',
          )}
        >
          <textarea
            aria-label="댓글 쓰기"
            rows={2}
            placeholder="댓글을 남겨 보세요"
            value={draft}
            disabled={disabled}
            onChange={(e) => onChange(clamp(e.target.value))}
            onFocus={() => setFocus(true)}
            onBlur={() => setFocus(false)}
            className="resize-none border-0 bg-transparent text-[15px] leading-[1.6] outline-none max-xs:text-base"
          />
          <div className="flex items-center gap-2.5">
            <span className="text-xs text-ink-mute">
              {len(draft)} / {COMMENT_MAX}
            </span>
            <button
              type="button"
              disabled={!hasDraft || sending || disabled}
              onClick={onSend}
              className={cn(
                'ml-auto h-10 rounded-xl px-[18px] text-sm font-extrabold transition-all duration-200',
                hasDraft ? `${grad} text-white` : 'bg-ink/[0.06] text-ink-mute',
                'disabled:opacity-70',
              )}
            >
              등록
            </button>
          </div>
        </div>
      </div>
      {error && (
        <p role="alert" className="break-words text-sm text-danger">
          {error}
        </p>
      )}
    </>
  );
}

/** 좁은 화면 아래에 붙는 입력줄 */
export function CommentDock({ draft, onChange, onSend, sending, disabled }: Props) {
  const hasDraft = draft.trim().length > 0;
  // 시안의 모바일 바(공감 · 입력 · 보내기). 공감 단추는 시안대로 공감 전용이고 본문의 공감 단추와 같은 상태를 나눈다
  return (
    <div className="glass-card fixed inset-x-0 bottom-[var(--dock)] z-[5] flex items-center gap-2 !rounded-none border-0 border-t !border-[var(--reply-bar-line)] !bg-[var(--reply-bar-bg)] px-3.5 pb-[18px] pt-2.5 fold:hidden">
      <LikeButton kind="LIKE" size="md" />
      <label className="flex h-12 min-w-0 flex-1 items-center rounded-[14px] bg-ink/5 px-3.5">
        {/* 위 칸과 같은 글을 담으므로 줄바꿈을 담는 칸이어야 한다 (#1287) — 한 줄 높이 · Enter 는 등록, Shift+Enter 는 줄바꿈 */}
        <textarea
          aria-label="댓글 쓰기 (아래 입력줄)"
          placeholder="댓글 남기기"
          rows={1}
          enterKeyHint="send"
          value={draft}
          disabled={disabled}
          onChange={(e) => onChange(clamp(e.target.value))}
          onKeyDown={(e) => !e.shiftKey && enter(onSend)(e)}
          className="h-6 w-full min-w-0 resize-none border-0 bg-transparent text-[15px] leading-6 outline-none max-xs:text-base"
        />
      </label>
      <button
        type="button"
        aria-label="댓글 등록"
        disabled={!hasDraft || sending || disabled}
        onClick={onSend}
        className={cn('inline-flex size-12 items-center justify-center rounded-[14px] text-white disabled:opacity-60', grad)}
      >
        <Send size={20} strokeWidth={2.4} aria-hidden="true" />
      </button>
    </div>
  );
}
