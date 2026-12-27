import { useEffect, useMemo, useRef, useState } from 'react';
import { Send } from 'lucide-react';
import { ApiError, COMMENT_MAX, Comment, CommentLikeState, createComment, deleteComment, listComments, reportComment, TimeoutError, type ReportReason } from '@/api';
import { formatAgo, formatDate } from '@/formatDate';
import { useAuth } from '@/lib/auth';
import { addRescue, dropNote, peekNote, saveNote } from '@/lib/draft';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { ReportDialog } from '@/components/ReportDialog';
import { LikeButton } from '@/components/LikeButton';
import { CommentLikeButton } from '@/components/CommentLikeButton';

const grad = 'bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)]';
const len = (s: string) => Array.from(s).length;
/** 글자 수는 코드포인트로 — 이모지 · 한글도 한 글자 (서버와 같다) */
const clamp = (s: string) => (len(s) > COMMENT_MAX ? Array.from(s).slice(0, COMMENT_MAX).join('') : s);
const textBtn = 'h-9 rounded-[10px] px-2.5 text-[13px] font-bold text-ink-sub hover:bg-ink/5';

type Sort = '인기' | '최신';

/** 줄 차례의 기억 (#1119) — 최상위 댓글의 차례와 베스트. 다시 정하는 때(처음 불러옴 · 정렬 단추 뒤 새 목록 · 최상위 댓글을 새로 씀)에만 만든다. */
type Layout = { sort: Sort; tops: number[]; bestId: number | null };

/**
 * 차례를 새로 정한다 — 인기: 최상위 댓글을 공감 수 많은 순(같으면 먼저 쓴 것)으로, 최신: 늦게 쓴 것부터. 지운 줄(대댓글이 남은 것)은 공감이 없으므로 인기에서 뒤로 간다.
 * 베스트는 인기순일 때 지우지 않은 최상위 중 공감 1 이상의 가장 많은 한 건(같으면 먼저 쓴 것). 서버가 준 공감 수로만 정한다.
 */
export function makeLayout(list: Comment[], sort: Sort): Layout {
  const tops = list.filter((c) => c.parentId === null);
  const live = tops.filter((c) => !c.deleted).sort((a, b) => b.likeCount - a.likeCount || a.id - b.id);
  const best = live[0] && live[0].likeCount >= 1 ? live[0].id : null;
  const order = sort === '인기' ? [...live, ...tops.filter((c) => c.deleted).sort((a, b) => a.id - b.id)] : [...tops].sort((a, b) => b.id - a.id);
  return { sort, tops: order.map((c) => c.id), bestId: sort === '인기' ? best : null };
}

/**
 * 기억해 둔 차례대로 줄을 놓는다 — 새로 받은 목록에 없는 줄(지운 것)은 빠지고, 새 최상위 댓글(남이 쓴 것)은 맨 아래, 대댓글은 부모 아래에 오래된 순.
 * 베스트는 기억해 둔 것이 아직 지우지 않은 줄일 때만 남는다.
 */
export function placeRows(list: Comment[], layout: Layout): { rows: Comment[]; bestId: number | null } {
  const byId = new Map(list.map((c) => [c.id, c]));
  const known = new Set(layout.tops);
  const fresh = list
    .filter((c) => c.parentId === null && !known.has(c.id))
    .sort((a, b) => a.id - b.id)
    .map((c) => c.id);
  const rows: Comment[] = [];
  for (const id of [...layout.tops, ...fresh]) {
    const t = byId.get(id);
    if (!t) continue;
    rows.push(t);
    list
      .filter((r) => r.parentId === id)
      .sort((a, b) => a.id - b.id)
      .forEach((r) => rows.push(r));
  }
  const best = layout.bestId !== null && byId.get(layout.bestId) && !byId.get(layout.bestId)!.deleted ? layout.bestId : null;
  return { rows, bestId: layout.sort === '인기' ? best : null };
}

/**
 * 글 상세의 댓글 (#1117) — 확정 시안의 「글 상세의 댓글」. 댓글 · 대댓글(한 단계) · 본인 삭제.
 * 글마다 key 로 새로 만들어져, 다른 글로 옮기면 쓰던 글 · 열린 답글 칸 · 진행 중이던 요청의 결과가 남지 않는다.
 * 댓글 공감 · 베스트 · 인기순 · 정렬 단추는 #1119 — 공감을 눌러도 줄은 움직이지 않고, 차례는 처음 불러올 때 · 정렬 단추를 누를 때 · 최상위 댓글을 새로 쓸 때만 다시 정한다(시안과 일부러 다르게). 신고는 #1127 — 남의 댓글(답글 포함)에 「신고」가 보이고 창은 글 상세와 같다. 뒤 이슈에서 넣는다: 관리자 삭제(#1128).
 */
export function Comments({ postId, say, onChanged }: { postId: number; say: (text: string) => void; onChanged: () => void }) {
  const { member } = useAuth();
  const [list, setList] = useState<Comment[] | null>(null);
  const [loadError, setLoadError] = useState('');
  // 로그인이 끊겨(401) 맡겨 둔 댓글 · 답글 · 신고 내용 — 같은 회원 · 같은 글의 것만 같은 자리에 되살린다 (#1243)
  const topKey = `comment:${postId}`;
  const replyKey = `reply:${postId}`;
  const reportKey = `report-comment:${postId}`;
  const [kept] = useState(() =>
    member
      ? {
          top: peekNote<string>(member.loginId, topKey),
          reply: peekNote<{ parentId: number | null; texts: Record<number, string> }>(member.loginId, replyKey),
          report: peekNote<{ commentId: number; why: ReportReason; text: string }>(member.loginId, reportKey),
        }
      : { top: null, reply: null, report: null },
  );
  const [draft, setDraft] = useState(kept.top ?? '');
  const restoredReport = useRef(kept.report); // 목록이 오면 그 댓글의 신고 창을 다시 연다 · 한 번만
  const [focus, setFocus] = useState(false);
  const [error, setError] = useState('');
  const [replyTo, setReplyTo] = useState<number | null>(kept.reply?.parentId ?? null);
  // 답글은 댓글마다 따로 둔다 — 칸을 닫았다 열거나 다른 댓글의 답글을 눌러도 쓰던 것이 남는다 (#1287)
  const [replyDrafts, setReplyDrafts] = useState<Record<number, string>>(kept.reply?.texts ?? {});
  const replyDraft = replyTo === null ? '' : (replyDrafts[replyTo] ?? '');
  const [replyError, setReplyError] = useState('');
  const [sending, setSending] = useState(false);
  const [asking, setAsking] = useState<Comment | null>(null);
  const [reporting, setReporting] = useState<Comment | null>(null);
  const [reported, setReported] = useState<number[]>([]); // 이 화면에서 신고했거나 이미 신고한 것으로 확인된 댓글 — 다시 누르면 창 없이 안내만
  const [deleting, setDeleting] = useState(false);
  const [askError, setAskError] = useState(''); // 삭제 창 안의 안내 — 시간 초과 때
  const [fresh, setFresh] = useState<number | null>(null);
  const [sort, setSort] = useState<Sort>('인기');
  const [layout, setLayout] = useState<Layout | null>(null);
  const alive = useRef(true);
  const sendingRef = useRef(false); // 등록 단추를 겹쳐 눌러도 한 번만
  const deletingRef = useRef(false);
  const loadSeq = useRef(0);
  const listRef = useRef<Comment[] | null>(null);
  const reorder = useRef<Sort | null>(null); // 다음에 적용되는 목록으로 차례를 새로 정해야 하면 그때의 정렬
  const reorderByButton = useRef(false); // 그 표시가 정렬 단추에서 온 것인가(실패하면 되돌린다) — 댓글을 새로 쓴 것이면 실패해도 남겨 「다시 시도」가 이어받는다
  const clock = useRef(0); // 공감을 누르거나 응답이 온 때 · 목록 요청을 보낸 때를 같은 눈금으로 센다
  const touched = useRef(new Map<number, number>()); // 댓글 → 마지막으로 공감을 건드린 눈금
  const confirmed = useRef(new Map<number, CommentLikeState>()); // 댓글 → 서버가 마지막으로 알려 준 공감 상태
  // 응답이 올 때의 칸 상태를 보기 위한 최신 값 — 보내는 사이 새로 쓴 글 · 다른 답글 칸을 지우지 않는다
  const latest = useRef({ draft: '', replyTo: null as number | null, replyDrafts: {} as Record<number, string> });
  latest.current = { draft, replyTo, replyDrafts };
  // 로그인이 풀리면(보내기 · 공감 · 정렬 · 삭제 · 신고 · 어떤 요청의 401 이든) 쓰던 댓글 · 답글을 맡긴다 — 한 곳에서 (#1243)
  const loginId = member?.loginId;
  useEffect(
    () =>
      addRescue(() => {
        if (!loginId) return;
        const l = latest.current;
        if (l.draft.trim()) saveNote(loginId, topKey, l.draft);
        if (Object.values(l.replyDrafts).some((t) => t.trim())) saveNote(loginId, replyKey, { parentId: l.replyTo, texts: l.replyDrafts });
      }),
    [loginId, topKey, replyKey],
  );
  const layoutRef = useRef<Layout | null>(null);
  layoutRef.current = layout;
  const sortRef = useRef<Sort>(sort);
  sortRef.current = sort;

  useEffect(() => {
    alive.current = true;
    // 한 번 되살렸으면 더는 들고 있지 않는다
    dropNote(topKey);
    dropNote(replyKey);
    dropNote(reportKey);
    return () => {
      alive.current = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 열 때 한 번만 되살린다 — 키(topKey · replyKey · reportKey)가 바뀌었다고 다시 지우면 안 된다
  }, []);

  const load = (nextSort?: Sort, byButton = false) => {
    const seq = ++loadSeq.current;
    const sentAt = ++clock.current;
    if (nextSort) {
      reorder.current = nextSort;
      reorderByButton.current = byButton;
    }
    setLoadError('');
    listComments(postId)
      .then((r) => {
        if (!alive.current || seq !== loadSeq.current) return; // 늦게 온 옛 요청의 답은 버린다 — 차례를 새로 정하라는 표시는 남아 다음 답이 받는다
        // 목록을 요청한 뒤에 누른 공감(또는 그 뒤 끝난 응답)은 이 목록의 값으로 덮지 않는다 — 서버가 마지막으로 알려 준 값(없으면 지금 보이는 값)을 둔다
        const prev = new Map((listRef.current ?? []).map((c) => [c.id, c]));
        const merged = r.map((c) => {
          if ((touched.current.get(c.id) ?? 0) <= sentAt) {
            confirmed.current.delete(c.id); // 마지막 누름보다 나중에 요청한 목록이다 — 옛 확인 값은 더 쓰지 않는다
            return c;
          }
          const conf = confirmed.current.get(c.id);
          const old = prev.get(c.id);
          return conf ? { ...c, liked: conf.liked, likeCount: conf.likeCount } : old ? { ...c, liked: old.liked, likeCount: old.likeCount } : c;
        });
        listRef.current = merged;
        setList(merged);
        if (reorder.current !== null || layoutRef.current === null) {
          setLayout(makeLayout(merged, reorder.current ?? sortRef.current));
          reorder.current = null;
        }
      })
      .catch((e: Error) => {
        if (!alive.current || seq !== loadSeq.current) return;
        setLoadError(e.message);
        if (reorder.current !== null && reorderByButton.current) {
          reorder.current = null;
          if (layoutRef.current) setSort(layoutRef.current.sort); // 정렬 단추는 보이는 차례를 따른다 — 「다시 시도」도 그 정렬로
        }
      });
  };
  const onLikeTouch = (id: number, res?: CommentLikeState) => {
    touched.current.set(id, ++clock.current);
    if (res) confirmed.current.set(id, res);
  };
  useEffect(load, [postId]);
  useEffect(() => {
    const r = restoredReport.current;
    if (!r || !list) return;
    const c = list.find((x) => x.id === r.commentId && !x.deleted && !x.mine);
    if (c) setReporting(c);
    else restoredReport.current = null; // 그사이 댓글이 없어졌다
  }, [list]);

  const total = list ? list.filter((c) => !c.deleted).length : 0;
  const { rows, bestId } = useMemo(() => (list && layout ? placeRows(list, layout) : { rows: [] as Comment[], bestId: null }), [list, layout]);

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
      } else if (latest.current.replyDrafts[parentId] === content) {
        // 보낸 글 그대로일 때만 비우고(닫아 둔 칸이어도) 그 칸이 열려 있으면 닫는다 — 보내는 사이 같은 칸에 이어 쓴 글은 남긴다
        setReplyDrafts((d) => Object.fromEntries(Object.entries(d).filter(([id]) => Number(id) !== parentId)));
        setReplyTo((open) => (open === parentId ? null : open));
      }
      setFresh(c.id);
      say(parentId === undefined ? '댓글을 남겼어요' : '답글을 남겼어요');
      // 화면의 목록을 손으로 맞추지 않고 서버의 목록을 다시 받는다 — 앞서 보낸 목록 요청의 답은 load 가 버린다
      // 최상위 댓글을 새로 쓰면 최신순으로 바꿔 내 댓글이 맨 위에 보인다(시안) — 답글은 정렬 · 차례를 바꾸지 않는다
      if (parentId === undefined) setSort('최신');
      load(parentId === undefined ? '최신' : undefined);
      onChanged();
    } catch (e) {
      if (!alive.current) return;
      // 시간 안에 응답이 없었다 — 올라갔을 수 있다. 자동으로 다시 보내지 않고 목록을 새로 받아 확인하게 한다 (#1243)
      const message =
        e instanceof TimeoutError
          ? `서버 응답이 늦어요. ${parentId === undefined ? '댓글' : '답글'}이 올라갔을 수 있으니 목록을 확인한 뒤 다시 등록해 주세요`
          : (e as Error).message;
      setErr(message);
      say(message); // 아래 입력줄에서 보냈거나 아래쪽 칸이면 위의 문구가 안 보인다 — 늘 보이는 자리에도 알린다
      // 그사이 글 · 댓글이 지워졌으면 보이는 목록이 틀린 것이다 — 다시 불러온다
      if ((e instanceof ApiError && (e.status === 404 || e.status === 409)) || e instanceof TimeoutError) {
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
    setAskError('');
    let keepOpen = false;
    try {
      await deleteComment(id);
      if (!alive.current) return;
      say('댓글을 지웠어요');
      load();
      onChanged();
    } catch (e) {
      if (!alive.current) return;
      if (e instanceof ApiError && e.status === 404) {
        // 이미 지워졌으면(다른 탭) 목록을 새로 맞춘다
        load();
        onChanged();
      } else if (e instanceof TimeoutError) {
        // 지워졌는지 모른다 — 창 안에 안내하고(닫을 수 있다) 목록을 다시 받아 보이는 것을 맞춘다 (#1243)
        keepOpen = true;
        setAskError(e.message);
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
        if (!keepOpen) setAsking(null);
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
            댓글 <span className="text-accent-text">{total}</span>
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
                  load(label, true); // 새 목록이 오면 한 번만 다시 줄을 세운다 — 그 전에는 지금 차례 그대로
                }}
                className={cn('h-[34px] rounded-[9px] px-3.5 text-sm', sort === label ? 'bg-raised font-extrabold shadow-[0_2px_8px_rgba(0,0,0,0.08)]' : 'font-medium text-ink')}
              >
                {label}
              </button>
            ))}
          </div>
        </div>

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
              disabled={list === null}
              onChange={(e) => setDraft(clamp(e.target.value))}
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
                disabled={!hasDraft || sending || list === null}
                onClick={() => send(draft)}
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

        {loadError && (
          <div role="alert" className="flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
            <span className="min-w-0 flex-1 break-words">{loadError}</span>
            <button type="button" onClick={() => load()} className="h-9 rounded-lg bg-surface px-3 text-sm font-bold text-ink">
              다시 시도
            </button>
          </div>
        )}
        {list === null && !loadError && <p className="py-4 text-center text-sm text-ink-mute">댓글을 불러오는 중…</p>}
        {list !== null && list.length === 0 && <p className="py-4 text-center text-sm text-ink-mute">아직 댓글이 없어요. 첫 댓글을 남겨 보세요.</p>}

        {rows.map((c) => {
          const reply = c.parentId !== null;
          const best = c.id === bestId;
          return (
            <div
              key={c.id}
              className={cn(
                'flex gap-2.5 rounded-[18px]',
                best ? 'bg-[linear-gradient(135deg,rgba(255,154,60,0.08),rgba(255,92,138,0.08))] p-3.5' : 'py-1',
                fresh === c.id && 'pop',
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
                      <b className="break-words">{c.author}</b>
                      {c.postAuthor && <span className="rounded-md bg-[#e8f3ff] px-[7px] py-0.5 text-[11px] font-extrabold text-[#1b64da]">작성자</span>}
                      {best && <span className="rounded-md bg-[linear-gradient(135deg,#ff9a3c,#ff5c8a)] px-[7px] py-0.5 text-[11px] font-extrabold text-white">베스트</span>}
                      <span className="text-[13px] text-ink-mute" title={formatDate(c.createdAt).full}>
                        {formatAgo(c.createdAt)}
                      </span>
                    </div>
                    <p className="whitespace-pre-wrap break-words text-[15px] leading-[1.65] text-ink-body">{c.content}</p>
                    <div className="-ml-2.5 flex gap-0.5">
                      <CommentLikeButton commentId={c.id} liked={c.liked} count={c.likeCount} source={list} onNotice={say} onTouch={onLikeTouch} onTimeout={() => load()} />
                      {!reply && (
                        <button
                          type="button"
                          className={textBtn}
                          onClick={() => {
                            setReplyTo(replyTo === c.id ? null : c.id);
                            setReplyError('');
                          }}
                        >
                          답글
                        </button>
                      )}
                      {c.mine ? (
                        <button
                          type="button"
                          className={cn(textBtn, 'hover:text-bad')}
                          onClick={() => {
                            setAskError('');
                            setAsking(c);
                          }}
                        >
                          삭제
                        </button>
                      ) : (
                        <button
                          type="button"
                          className={textBtn}
                          aria-label={`${c.author}님의 댓글 신고`}
                          onClick={() => (reported.includes(c.id) ? say('이미 신고했어요') : setReporting(c))}
                        >
                          신고
                        </button>
                      )}
                    </div>
                  </>
                )}
                {replyTo === c.id && !c.deleted && (
                  <>
                    <div className="pop mt-1 flex gap-2">
                      <label className="flex h-11 flex-1 items-center rounded-xl border-[1.5px] border-accent bg-surface px-3">
                        <input
                          autoFocus
                          aria-label="답글 쓰기"
                          placeholder={`${c.author}님에게 답글`}
                          value={replyDraft}
                          onChange={(e) => setReplyDrafts((d) => ({ ...d, [c.id]: clamp(e.target.value) }))}
                          onKeyDown={enter(() => send(replyDraft, c.id))}
                          className="w-full min-w-0 scroll-mb-28 border-0 bg-transparent text-sm outline-none max-xs:text-base"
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
        })}
      </section>

      {/* 좁은 화면 아래에 붙는 입력줄 — 시안의 모바일 바(공감 · 입력 · 보내기). 공감 단추는 시안대로 공감 전용이고 본문의 공감 단추와 같은 상태를 나눈다 */}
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
            disabled={list === null}
            onChange={(e) => setDraft(clamp(e.target.value))}
            onKeyDown={(e) => !e.shiftKey && enter(() => send(draft))(e)}
            className="h-6 w-full min-w-0 resize-none border-0 bg-transparent text-[15px] leading-6 outline-none max-xs:text-base"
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

      {reporting && (
        <ReportDialog
          target={`${reporting.author}님의 댓글`}
          onSend={async (reason, detail) => {
            await reportComment(reporting.id, reason, detail);
          }}
          saved={restoredReport.current && restoredReport.current.commentId === reporting.id ? restoredReport.current : undefined}
          onLost={(why, text) => member && saveNote(member.loginId, reportKey, { commentId: reporting.id, why, text })}
          onClose={() => {
            restoredReport.current = null;
            setReporting(null);
          }}
          onDone={(r, message) => {
            restoredReport.current = null;
            if (!alive.current) return;
            const id = reporting.id;
            setReporting(null);
            if (r === 'missing') {
              // 그사이 댓글이 지워졌다 — 안내하고 목록을 새로 맞춘다(댓글 지우기가 404 를 받았을 때와 같다)
              say(message ?? '댓글이 없어요');
              load();
              onChanged();
              return;
            }
            setReported((l) => (l.includes(id) ? l : [...l, id]));
            say(r === 'sent' ? '신고를 보냈어요' : '이미 신고했어요');
          }}
        />
      )}
      {asking && (
        <ConfirmDialog
          title="이 댓글을 지울까요?"
          text={askReplies ? '답글이 달려 있어서 「삭제된 댓글」로 남아요. 지우면 되돌릴 수 없어요.' : '지우면 되돌릴 수 없어요.'}
          cancelLabel="그대로 두기"
          okLabel="지우기"
          busy={deleting}
          error={askError}
          onCancel={() => {
            setAsking(null);
            setAskError('');
          }}
          onOk={remove}
        />
      )}
    </>
  );
}
