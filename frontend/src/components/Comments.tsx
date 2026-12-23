import { useEffect, useMemo, useRef, useState } from 'react';
import { Heart, Send } from 'lucide-react';
import { ApiError, COMMENT_MAX, Comment, createComment, deleteComment, listComments } from '@/api';
import { formatAgo, formatDate } from '@/formatDate';
import { useAuth } from '@/lib/auth';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { LikeButton } from '@/components/LikeButton';
import { LikeScope, useLike } from '@/components/LikeScope';

const grad = 'bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)]';
const len = (s: string) => Array.from(s).length;
/** 글자 수는 코드포인트로 — 이모지 · 한글도 한 글자 (서버와 같다) */
const clamp = (s: string) => (len(s) > COMMENT_MAX ? Array.from(s).slice(0, COMMENT_MAX).join('') : s);
const textBtn = 'h-9 rounded-[10px] px-2.5 text-[13px] font-bold text-ink-sub hover:bg-ink/5';

type Sort = '인기' | '최신';

/**
 * 보이는 차례 (#1119) — 인기: 최상위 댓글을 공감 수 많은 순(같으면 먼저 쓴 것)으로, 최신: 늦게 쓴 것부터. 대댓글은 어느 쪽이든 부모 아래에 오래된 순.
 * 베스트는 인기순일 때 공감 1 이상 중 가장 많은 한 건(같으면 먼저 쓴 것). 서버가 준 공감 수로만 정하므로 누르는 동안에는 순서가 바뀌지 않는다.
 */
export function orderComments(list: Comment[], sort: Sort): { rows: Comment[]; bestId: number | null } {
  const tops = list.filter((c) => c.parentId === null && !c.deleted);
  const byPopular = [...tops].sort((a, b) => b.likeCount - a.likeCount || a.id - b.id);
  const best = byPopular[0] && byPopular[0].likeCount >= 1 ? byPopular[0].id : null;
  const deletedTops = list.filter((c) => c.parentId === null && c.deleted);
  const topOrder = sort === '인기' ? [...byPopular, ...deletedTops.sort((a, b) => a.id - b.id)] : [...tops, ...deletedTops].sort((a, b) => b.id - a.id);
  const rows: Comment[] = [];
  for (const t of topOrder) {
    rows.push(t);
    list.filter((r) => r.parentId === t.id).sort((a, b) => a.id - b.id).forEach((r) => rows.push(r));
  }
  return { rows, bestId: sort === '인기' ? best : null };
}

/** 댓글 공감 단추 (#1119) — 시안: 테두리 없는 하트와 숫자. 상태와 요청은 LikeScope 가 갖는다(글 공감과 같은 규칙). */
function CommentLike() {
  const { liked, count, burst, toggle } = useLike();
  return (
    <button
      type="button"
      onClick={toggle}
      aria-pressed={liked}
      aria-label={`공감 ${count.toLocaleString('ko-KR')}`}
      className={cn('inline-flex h-9 items-center gap-[5px] rounded-[10px] px-2.5 text-[13px] font-bold hover:bg-ink/5', liked ? 'text-[#e5304a]' : 'text-ink-sub')}
    >
      <Heart size={16} strokeWidth={2.2} aria-hidden="true" className={burst ? 'burst' : ''} stroke="#f04452" fill={liked ? '#f04452' : 'none'} />
      <span aria-hidden="true">{count.toLocaleString('ko-KR')}</span>
    </button>
  );
}

/**
 * 글 상세의 댓글 (#1117) — 확정 시안의 「글 상세의 댓글」. 댓글 · 대댓글(한 단계) · 본인 삭제.
 * 글마다 key 로 새로 만들어져, 다른 글로 옮기면 쓰던 글 · 열린 답글 칸 · 진행 중이던 요청의 결과가 남지 않는다.
 * 댓글 공감 · 베스트 · 인기순 · 정렬 단추는 #1119. 뒤 이슈에서 넣는다: 신고(#1127) · 관리자 삭제(#1128).
 */
export function Comments({ postId, say, onChanged }: { postId: number; say: (text: string) => void; onChanged: () => void }) {
  const { member } = useAuth();
  const [list, setList] = useState<Comment[] | null>(null);
  const [loadError, setLoadError] = useState('');
  const [draft, setDraft] = useState('');
  const [focus, setFocus] = useState(false);
  const [error, setError] = useState('');
  const [replyTo, setReplyTo] = useState<number | null>(null);
  const [replyDraft, setReplyDraft] = useState('');
  const [replyError, setReplyError] = useState('');
  const [sending, setSending] = useState(false);
  const [asking, setAsking] = useState<Comment | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [fresh, setFresh] = useState<number | null>(null);
  const [sort, setSort] = useState<Sort>('인기');
  const alive = useRef(true);
  const sendingRef = useRef(false); // 등록 단추를 겹쳐 눌러도 한 번만
  const deletingRef = useRef(false);
  const loadSeq = useRef(0);
  // 응답이 올 때의 칸 상태를 보기 위한 최신 값 — 보내는 사이 새로 쓴 글 · 다른 답글 칸을 지우지 않는다
  const latest = useRef({ draft: '', replyTo: null as number | null, replyDraft: '' });
  latest.current = { draft, replyTo, replyDraft };

  useEffect(() => {
    alive.current = true;
    return () => {
      alive.current = false;
    };
  }, []);

  const load = () => {
    const seq = ++loadSeq.current;
    setLoadError('');
    listComments(postId)
      .then((r) => alive.current && seq === loadSeq.current && setList(r))
      .catch((e: Error) => alive.current && seq === loadSeq.current && setLoadError(e.message));
  };
  useEffect(load, [postId]); // eslint-disable-line react-hooks/exhaustive-deps

  const total = list ? list.filter((c) => !c.deleted).length : 0;
  const { rows, bestId } = useMemo(() => orderComments(list ?? [], sort), [list, sort]);

  const send = async (content: string, parentId?: number) => {
    const text = content.trim();
    if (!text || sendingRef.current || list === null) return;
    sendingRef.current = true;
    setSending(true);
    const setErr = parentId === undefined ? setError : setReplyError;
    setErr('');
    try {
      const c = await createComment(postId, text, parentId);
      if (!alive.current) return;
      // 보낸 글과 지금 칸의 글이 같을 때만 비운다 — 기다리는 사이 새로 쓴 글을 지우지 않는다. 답글 칸도 보낸 그 칸일 때만 닫는다.
      if (parentId === undefined) {
        if (latest.current.draft === content) setDraft('');
      } else if (latest.current.replyTo === parentId && latest.current.replyDraft === content) {
        // 그 칸이 아직 열려 있고 보낸 글 그대로일 때만 비우고 닫는다 — 보내는 사이 같은 칸에 이어 쓴 글은 남긴다
        setReplyDraft('');
        setReplyTo(null);
      }
      setFresh(c.id);
      if (parentId === undefined) setSort('최신'); // 시안: 새 댓글을 남기면 최신순으로 바꿔 내 댓글이 맨 위에 보인다
      say(parentId === undefined ? '댓글을 남겼어요' : '답글을 남겼어요');
      // 화면의 목록을 손으로 맞추지 않고 서버의 목록을 다시 받는다 — 앞서 보낸 목록 요청의 답은 load 가 버린다
      load();
      onChanged();
    } catch (e) {
      if (!alive.current) return;
      setErr((e as Error).message);
      say((e as Error).message); // 아래 입력줄에서 보냈거나 아래쪽 칸이면 위의 문구가 안 보인다 — 늘 보이는 자리에도 알린다
      // 그사이 글 · 댓글이 지워졌으면 보이는 목록이 틀린 것이다 — 다시 불러온다
      if (e instanceof ApiError && (e.status === 404 || e.status === 409)) {
        load();
        onChanged();
      }
    } finally {
      sendingRef.current = false;
      if (alive.current) setSending(false);
    }
  };

  const remove = async () => {
    if (!asking || deletingRef.current) return;
    const id = asking.id;
    deletingRef.current = true;
    setDeleting(true);
    try {
      await deleteComment(id);
      if (!alive.current) return;
      say('댓글을 지웠어요');
      load();
      onChanged();
    } catch (e) {
      if (!alive.current) return;
      // 이미 지워졌으면(다른 탭) 목록을 새로 맞춘다
      if (e instanceof ApiError && e.status === 404) {
        load();
        onChanged();
      } else {
        setError((e as Error).message);
        say((e as Error).message);
      }
    } finally {
      deletingRef.current = false;
      if (alive.current) {
        setDeleting(false);
        setAsking(null);
      }
    }
  };

  // 한글 조합 중의 Enter 는 글자를 마치는 키다 — 등록으로 보지 않는다
  const enter = (fn: () => void) => (e: React.KeyboardEvent) => {
    if (e.key === 'Enter' && !e.nativeEvent.isComposing) {
      e.preventDefault();
      fn();
    }
  };

  const hasDraft = draft.trim().length > 0;
  const me = member?.nickname ?? '';
  const askReplies = asking ? (list ?? []).some((x) => x.parentId === asking.id) : false;
  return (
    <>
      <section className="glass-card flex flex-col gap-4 rounded-[28px] px-[18px] py-5 xs:px-8 xs:py-[26px]" aria-label="댓글">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 className="text-xl font-black tracking-[-0.02em]">
            댓글 <span className="text-accent">{total}</span>
          </h2>
          <div role="group" aria-label="댓글 정렬" className="inline-flex rounded-xl bg-ink/5 p-[3px]">
            {(['인기', '최신'] as const).map((label) => (
              <button
                key={label}
                type="button"
                aria-pressed={sort === label}
                onClick={() => {
                  if (sort === label) return;
                  setSort(label);
                  load(); // 그동안 눌린 공감을 반영한 순서로 — 누르는 동안은 바뀌지 않고, 정렬을 고를 때 맞춘다
                }}
                className={cn('h-[34px] rounded-[9px] px-3.5 text-sm', sort === label ? 'bg-white font-extrabold shadow-[0_2px_8px_rgba(0,0,0,0.08)]' : 'font-medium text-ink-sub')}
              >
                {label}
              </button>
            ))}
          </div>
        </div>

        <div className="flex items-start gap-2.5">
          <Avatar name={me || '?'} className="size-10 text-[15px]" />
          <div
            className={cn(
              'flex min-w-0 flex-1 flex-col gap-2 rounded-[18px] border-[1.5px] bg-white px-3.5 py-3 transition-all duration-200',
              focus ? 'border-accent shadow-[0_0_0_4px_rgba(91,91,247,0.13)]' : 'border-ink/10',
            )}
          >
            <textarea
              aria-label="댓글 쓰기"
              rows={2}
              placeholder="댓글을 남겨 보세요"
              value={draft}
              disabled={list === null}
              onChange={(e) => setDraft(clamp(e.target.value))}
              onFocus={() => setFocus(true)}
              onBlur={() => setFocus(false)}
              className="resize-none border-0 bg-transparent text-[15px] leading-[1.6] outline-none"
            />
            <div className="flex items-center gap-2.5">
              <span className="text-xs text-ink-mute">
                {len(draft)} / {COMMENT_MAX}
              </span>
              <button
                type="button"
                disabled={!hasDraft || sending || list === null}
                onClick={() => send(draft)}
                className={cn('ml-auto h-10 rounded-xl px-[18px] text-sm font-extrabold transition-all duration-200', hasDraft ? `${grad} text-white` : 'bg-ink/[0.06] text-ink-mute', 'disabled:opacity-70')}
              >
                등록
              </button>
            </div>
          </div>
        </div>
        {error && <p role="alert" className="break-words text-sm text-danger">{error}</p>}

        {loadError && (
          <div role="alert" className="flex flex-wrap items-center gap-3 rounded-xl bg-red-50 px-4 py-3 text-danger">
            <span className="min-w-0 flex-1 break-words">{loadError}</span>
            <button type="button" onClick={load} className="h-9 rounded-lg bg-white px-3 text-sm font-bold text-ink">다시 시도</button>
          </div>
        )}
        {list === null && !loadError && <p className="py-4 text-center text-sm text-ink-mute">댓글을 불러오는 중…</p>}
        {list !== null && list.length === 0 && <p className="py-4 text-center text-sm text-ink-mute">아직 댓글이 없어요. 첫 댓글을 남겨 보세요.</p>}

        {rows.map((c) => {
          const reply = c.parentId !== null;
          const best = c.id === bestId;
          return (
            <div key={c.id} className={cn('flex gap-2.5 rounded-[18px]', best ? 'bg-[linear-gradient(135deg,rgba(255,154,60,0.08),rgba(255,92,138,0.08))] p-3.5' : 'py-1', fresh === c.id && 'pop', reply && 'ml-9 xs:ml-12')}>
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
                      <b className="break-words">{c.author}</b>
                      {c.postAuthor && <span className="rounded-md bg-[#e8f3ff] px-[7px] py-0.5 text-[11px] font-extrabold text-[#1b64da]">작성자</span>}
                      {best && <span className="rounded-md bg-[linear-gradient(135deg,#ff9a3c,#ff5c8a)] px-[7px] py-0.5 text-[11px] font-extrabold text-white">베스트</span>}
                      <span className="text-[13px] text-ink-mute" title={formatDate(c.createdAt).full}>
                        {formatAgo(c.createdAt)}
                      </span>
                    </div>
                    <p className="whitespace-pre-wrap break-words text-[15px] leading-[1.65] text-[#333d4b]">{c.content}</p>
                    <div className="-ml-2.5 flex gap-0.5">
                      <LikeScope key={c.id} target="comment" postId={c.id} liked={c.liked} count={c.likeCount} onNotice={say}>
                        <CommentLike />
                      </LikeScope>
                      {!reply && (
                        <button
                          type="button"
                          className={textBtn}
                          onClick={() => {
                            setReplyTo(replyTo === c.id ? null : c.id);
                            setReplyDraft('');
                            setReplyError('');
                          }}
                        >
                          답글
                        </button>
                      )}
                      {c.mine && (
                        <button type="button" className={cn(textBtn, 'hover:text-[#b4232f]')} onClick={() => setAsking(c)}>
                          삭제
                        </button>
                      )}
                    </div>
                  </>
                )}
                {replyTo === c.id && !c.deleted && (
                  <>
                    <div className="pop mt-1 flex gap-2">
                      <label className="flex h-11 flex-1 items-center rounded-xl border-[1.5px] border-accent bg-white px-3">
                        <input
                          autoFocus
                          aria-label="답글 쓰기"
                          placeholder={`${c.author}님에게 답글`}
                          value={replyDraft}
                          onChange={(e) => setReplyDraft(clamp(e.target.value))}
                          onKeyDown={enter(() => send(replyDraft, c.id))}
                          className="w-full min-w-0 scroll-mb-28 border-0 bg-transparent text-sm outline-none"
                        />
                      </label>
                      <button
                        type="button"
                        disabled={!replyDraft.trim() || sending}
                        onClick={() => send(replyDraft, c.id)}
                        className={cn('h-11 rounded-xl px-3.5 text-sm font-extrabold text-white disabled:opacity-60', grad)}
                      >
                        답글
                      </button>
                    </div>
                    {replyError && <p role="alert" className="break-words text-sm text-danger">{replyError}</p>}
                  </>
                )}
              </div>
            </div>
          );
        })}
      </section>

      {/* 좁은 화면 아래에 붙는 입력줄 — 시안의 모바일 바(공감 · 입력 · 보내기). 공감 단추는 #1116 의 것이라 본문 단추와 같은 상태를 나눈다 */}
      <div className="glass-card fixed inset-x-0 bottom-0 z-[5] flex items-center gap-2 !rounded-none border-0 border-t !border-[rgba(25,31,40,0.08)] !bg-[rgba(255,255,255,0.88)] px-3.5 pb-[18px] pt-2.5 fold:hidden">
        <LikeButton size="md" />
        <label className="flex h-12 min-w-0 flex-1 items-center rounded-[14px] bg-ink/5 px-3.5">
          <input
            aria-label="댓글 쓰기 (아래 입력줄)"
            placeholder="댓글 남기기"
            value={draft}
            disabled={list === null}
            onChange={(e) => setDraft(clamp(e.target.value))}
            onKeyDown={enter(() => send(draft))}
            className="w-full min-w-0 border-0 bg-transparent text-[15px] outline-none"
          />
        </label>
        <button
          type="button"
          aria-label="댓글 등록"
          disabled={!hasDraft || sending || list === null}
          onClick={() => send(draft)}
          className={cn('inline-flex size-12 items-center justify-center rounded-[14px] text-white disabled:opacity-60', grad)}
        >
          <Send size={20} strokeWidth={2.4} aria-hidden="true" />
        </button>
      </div>

      {asking && (
        <ConfirmDialog
          title="이 댓글을 지울까요?"
          text={askReplies ? '답글이 달려 있어서 「삭제된 댓글」로 남아요. 지우면 되돌릴 수 없어요.' : '지우면 되돌릴 수 없어요.'}
          cancelLabel="그대로 두기"
          okLabel="지우기"
          busy={deleting}
          onCancel={() => setAsking(null)}
          onOk={remove}
        />
      )}
    </>
  );
}
