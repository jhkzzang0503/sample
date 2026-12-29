import { useEffect, useRef, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { Link, Navigate, useLocation, useNavigate, useNavigationType, useParams } from 'react-router-dom';
import { ChevronLeft, Flag, Link2 } from 'lucide-react';
import { ApiError, deletePost, getPost, listPosts, Post, reportPost, setSolved, TimeoutError } from '@/api';
import { formatLong } from '@/formatDate';
import { parseCount } from '@/lib/author';
import { safeBack, useAuth } from '@/lib/auth';
import { peekNote, dropNote, saveNote } from '@/lib/draft';
import { isGone, markGone } from '@/lib/gone';
import { setFlash } from '@/lib/flash';
import { forgetPostLists } from '@/lib/query';
import { boardTone, QUESTION_BOARD, questionStatus } from '@/lib/board';
import { readMinutes } from '@/lib/text';
import { Avatar } from '@/components/Avatar';
import { Comments } from '@/components/Comments';
import { LikeButton } from '@/components/LikeButton';
import { LikeScope } from '@/components/LikeScope';
import { SaveButton } from '@/components/SaveButton';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { ReportDialog } from '@/components/ReportDialog';
import type { ReportReason } from '@/api';
import { Notice } from '@/components/Notice';

type State = { kind: 'loading' } | { kind: 'ok'; post: Post } | { kind: 'missing' } | { kind: 'error'; message: string };

/** 글 상세 — 확정 시안의 글 상세 (#1115) · 댓글 · 질문 글의 해결 표시 (#1117). 저장 (#1126) · 신고 (#1127). */
export default function PostDetailPage() {
  const { id } = useParams();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const location = useLocation();
  const navType = useNavigationType();
  // 목록에서 열었으면 보던 쪽으로 · 주소로 바로 열었으면 1쪽
  // 앱 안 주소만 받는다 (#1243)
  const back = safeBack((location.state as { from?: unknown } | null)?.from) ?? '/boards';
  const { member } = useAuth();
  const reportKey = `report-post:${id}`;
  // 로그인이 끊겨 맡겨 둔 신고 내용이 있으면(같은 회원 · 같은 글) 같은 자리에서 신고 창을 다시 연다 (#1243)
  const [savedReport] = useState(() => (member ? peekNote<{ why: ReportReason; text: string }>(member.loginId, reportKey) : null));
  const [state, setState] = useState<State>({ kind: 'loading' });
  const [related, setRelated] = useState<Post[]>([]);
  const [tick, setTick] = useState(0); // 글 불러오기 「다시 시도」 (#1287)
  const [error, setError] = useState('');
  const [asking, setAsking] = useState(false);
  const restoreId = useRef(savedReport ? id : undefined); // 되살린 신고 내용은 처음 연 그 글의 신고 창에서 한 번만
  const [reporting, setReporting] = useState(() => savedReport !== null);
  const [askError, setAskError] = useState('');
  const [reported, setReported] = useState<number[]>([]); // 이 화면에서 신고했거나 이미 신고한 것으로 확인된 글 — 다시 누르면 창 없이 안내만
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(0);
  const [toast, setToast] = useState('');
  const mounted = useRef(true);
  const currentId = useRef(id);
  const inflight = useRef(false);
  const solving = useRef(false);
  const metaSeq = useRef(0); // 글의 댓글 수 · 해결을 받는 요청의 순서 — 옛 요청의 답은 버린다
  const [solveBusy, setSolveBusy] = useState(false);
  const toastTimer = useRef<number | undefined>(undefined);
  currentId.current = id;
  useEffect(() => {
    mounted.current = true;
    dropNote(reportKey); // 한 번 되살렸으면 더는 들고 있지 않는다
    return () => {
      mounted.current = false;
      window.clearTimeout(toastTimer.current);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 화면을 열 때와 떠날 때 한 번씩만 돈다 — 안에서 읽는 값이 바뀌었다고 다시 돌리면 안 된다
  }, []);

  useEffect(() => {
    let alive = true;
    setState({ kind: 'loading' });
    setRelated([]);
    setError('');
    setAsking(false);
    setAskError('');
    setReporting(restoreId.current === id);
    const n = parseCount(id);
    if (n === null || n <= 0) {
      setState({ kind: 'missing' });
      return;
    }
    getPost(n)
      .then((post) => {
        if (!alive) return;
        setState({ kind: 'ok', post });
        // 같은 게시판의 다른 글 — 못 불러오면 칸을 감춘다
        listPosts(0, 4, post.boardId)
          .then((r) => alive && setRelated(r.content.filter((p) => p.id !== post.id).slice(0, 3)))
          .catch(() => undefined);
      })
      .catch((e: Error) => {
        if (!alive) return;
        setState(e instanceof ApiError && e.status === 404 ? { kind: 'missing' } : { kind: 'error', message: e.message });
      });
    return () => {
      alive = false;
    };
  }, [id, tick]);

  // 읽은 정도 — 맨 위 가는 줄
  useEffect(() => {
    const onScroll = () => {
      const el = document.documentElement;
      const max = el.scrollHeight - window.innerHeight;
      setProgress(max > 0 ? Math.min(100, Math.round((window.scrollY / max) * 100)) : 0);
    };
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    window.addEventListener('resize', onScroll);
    return () => {
      window.removeEventListener('scroll', onScroll);
      window.removeEventListener('resize', onScroll);
    };
  }, [state.kind, id]);

  // 이 화면에서 지운 글이면 뒤로 가기로 와도 지운 글 화면을 보이지 않고 온 곳으로 보낸다 (#1243)
  // (뒤로 가기로 들어올 때만 — 다시 누르거나 주소로 열면 서버에 묻는다)
  if (navType === 'POP' && isGone(parseCount(id))) return <Navigate to={back} replace />;
  if (state.kind === 'loading') return <p className="py-10 text-center text-ink-mute">불러오는 중…</p>;
  if (state.kind === 'missing') return <Notice title="글이 없습니다" detail="지워졌거나 주소가 잘못되었습니다." back={back} />;
  if (state.kind === 'error') return <Notice title="글을 불러오지 못했습니다" detail={state.message} back={back} onRetry={() => setTick((t) => t + 1)} />;

  const { post } = state;
  const say = (text: string) => {
    window.clearTimeout(toastTimer.current);
    setToast(text);
    toastTimer.current = window.setTimeout(() => setToast(''), 2200);
  };
  // 댓글을 쓰거나 지운 뒤 글의 댓글 수 · 답변 수를 새로 받는다 — 조회 수는 올리지 않는다(count=false). 그사이 다른 글로 옮겼으면 쓰지 않는다.
  const refreshMeta = () => {
    const seq = ++metaSeq.current;
    getPost(post.id, false)
      .then((p) => mounted.current && currentId.current === id && seq === metaSeq.current && setState({ kind: 'ok', post: { ...p, viewCount: post.viewCount } }))
      .catch(() => undefined);
  };
  const toggleSolved = async () => {
    if (solving.current) return;
    solving.current = true;
    setSolveBusy(true);
    setError('');
    try {
      const p = await setSolved(post.id, !post.solved);
      if (mounted.current && currentId.current === id) {
        metaSeq.current++; // 해결을 누르기 전에 보낸 새로 받기가 늦게 와도 이 값을 되돌리지 못하게
        setState({ kind: 'ok', post: p });
        say(p.solved ? '해결로 표시했어요' : '해결 표시를 풀었어요');
      }
    } catch (e) {
      if (mounted.current && currentId.current === id) setError((e as Error).message);
    } finally {
      forgetPostLists(queryClient); // 됐거나 · 응답이 늦어 모르는 경우 모두 — 「답 기다림」 · 「해결」 목록에 옛 상태가 먼저 보이지 않게 (#1250)
      solving.current = false;
      if (mounted.current) setSolveBusy(false);
    }
  };
  const copyLink = async () => {
    try {
      await navigator.clipboard.writeText(window.location.href);
      say('링크를 복사했어요');
    } catch {
      say('링크를 복사하지 못했어요');
    }
  };
  const remove = async () => {
    if (inflight.current) return;
    inflight.current = true;
    setError('');
    setAskError('');
    setBusy(true);
    try {
      await deletePost(post.id);
      // 응답이 늦어 이미 다른 화면으로 옮겨 갔으면 화면을 끌고 가지 않는다
      markGone(post.id);
      if (mounted.current && currentId.current === id) navigate(back, { replace: true }); // 지운 글 화면이 기록에 남지 않게 바꿔 쓴다
    } catch (e) {
      if (e instanceof ApiError && e.status === 404) {
        // 찾을 수 없다 — 지운 것이라고 단정하지 않는다(숨긴 게시판의 글일 수 있다) · 지운 글로 기억하지 않는다. 온 곳으로 옮기며 알린다 (#1243)
        if (mounted.current && currentId.current === id) {
          setFlash('글이 없어요. 이미 지워졌을 수 있어요');
          navigate(back, { replace: true });
        }
      } else if (mounted.current && currentId.current === id) {
        if (e instanceof TimeoutError)
          setAskError(e.message); // 창 안에 안내하고 닫을 수 있다 — 지워졌는지는 목록에서 확인
        else {
          setAsking(false);
          setError((e as Error).message);
        }
      }
    } finally {
      forgetPostLists(queryClient); // 지웠거나 · 이미 없거나 · 응답이 늦어 모르는 경우 모두 — 받아 둔 목록을 믿지 않는다 (#1250)
      inflight.current = false;
      if (mounted.current) setBusy(false);
    }
  };

  const status = questionStatus(post);
  const glass = 'glass-card rounded-[28px]';
  const iconBtn = 'inline-flex size-11 items-center justify-center rounded-[14px] bg-ink/5 hover:bg-ink/10';
  return (
    <LikeScope
      key={post.id}
      postId={post.id}
      initial={{ my: post.myReaction ?? null, LIKE: post.likeCount, HELPFUL: post.helpfulCount ?? 0, FUNNY: post.funnyCount ?? 0 }}
      onNotice={say}
    >
      <div aria-hidden="true" className="pointer-events-none fixed inset-x-0 top-0 z-20 h-[3px]">
        <div className="h-[3px] bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)] transition-[width] duration-100 ease-linear" style={{ width: `${progress}%` }} />
      </div>

      <div className="mb-4 flex items-center gap-3">
        <Link to={back} aria-label="목록" className={iconBtn}>
          <ChevronLeft size={20} strokeWidth={2.4} aria-hidden="true" />
        </Link>
        <span className="hidden text-sm text-ink-mute xs:inline">
          ›{' '}
          <Link to={`/boards?board=${post.boardId}`} className="hover:underline">
            {post.boardName} 게시판
          </Link>
        </span>
        {/* 시안: 머리 오른쪽에 저장 · 신고(남의 글만) · 링크 복사 */}
        <div className="ml-auto flex gap-2">
          <SaveButton key={post.id} postId={post.id} initial={post.saved ?? false} onNotice={say} />
          {!post.mine && (
            <button type="button" aria-label="이 글 신고" onClick={() => (reported.includes(post.id) ? say('이미 신고했어요') : setReporting(true))} className={iconBtn}>
              <Flag size={20} strokeWidth={2.2} aria-hidden="true" />
            </button>
          )}
          <button type="button" onClick={copyLink} aria-label="링크 복사" className={iconBtn}>
            <Link2 size={20} strokeWidth={2.2} aria-hidden="true" />
          </button>
        </div>
      </div>

      <div className="flex flex-col gap-6 lg:flex-row lg:items-start">
        <div className="flex min-w-0 flex-col gap-4 lg:flex-[999_1_560px]">
          <article className={`${glass} flex flex-col gap-[18px] p-5 xs:px-9 xs:py-8`}>
            <div className="flex flex-wrap gap-2">
              <span className="rounded-[10px] px-2.5 py-[5px] text-xs font-extrabold" style={boardTone(post.boardName)}>
                {post.boardName}
              </span>
              {post.boardName === QUESTION_BOARD && (
                <span className="rounded-[10px] px-2.5 py-[5px] text-xs font-extrabold" style={{ backgroundColor: status.bg, color: status.fg }}>
                  {status.label}
                  {!post.solved && post.answerCount > 0 && ` ${post.answerCount}`}
                </span>
              )}
            </div>
            <h1 className="break-words text-[23px] font-black leading-[1.3] tracking-[-0.035em] xs:text-[32px]">{post.title}</h1>
            <div className="flex flex-wrap items-center gap-3">
              <Avatar name={post.author} photo={post.authorPhoto} className="size-[46px] text-[17px]" />
              <span className="flex min-w-0 flex-col">
                <span className="break-words font-extrabold">{post.author}</span>
                <span className="text-[13px] text-ink-mute">
                  {formatLong(post.createdAt)} · 조회 {post.viewCount.toLocaleString('ko-KR')} · 읽는 데 {readMinutes(post.content)}분
                </span>
              </span>
              {post.mine && (
                <span className="ml-auto flex flex-wrap gap-2">
                  {post.boardName === QUESTION_BOARD && (
                    <button
                      type="button"
                      disabled={solveBusy}
                      aria-pressed={post.solved}
                      onClick={toggleSolved}
                      className={`h-10 rounded-xl px-4 text-sm font-extrabold disabled:opacity-50 ${post.solved ? 'border-[1.5px] border-ink/12 bg-surface' : 'bg-[#e5fbf1] text-[#0b7a54]'}`}
                    >
                      {post.solved ? '해결 취소' : '해결'}
                    </button>
                  )}
                  <Link
                    to={`/posts/${post.id}/edit`}
                    state={{ from: back }}
                    className="inline-flex h-10 items-center rounded-xl border-[1.5px] border-ink/12 bg-surface px-4 text-sm font-extrabold hover:bg-accent-soft"
                  >
                    수정
                  </Link>
                  <button
                    type="button"
                    disabled={busy}
                    onClick={() => {
                      setAskError('');
                      setAsking(true);
                    }}
                    className="h-10 rounded-xl bg-bad-soft px-4 text-sm font-extrabold text-bad disabled:opacity-50"
                  >
                    삭제
                  </button>
                </span>
              )}
            </div>
            {error && (
              <p role="alert" className="break-words text-danger">
                {error}
              </p>
            )}
            <p className="whitespace-pre-wrap break-words text-[17px] leading-[1.85] text-ink-body">{post.content}</p>
            {post.images && post.images.length > 0 && (
              // 글에 붙은 사진 (#1118) — 누르면 원본을 새 창에서 연다
              <div className="flex flex-col gap-3">
                {post.images.map((im, i) => (
                  <a key={im.id} href={im.url} target="_blank" rel="noopener noreferrer" className="block overflow-hidden rounded-[18px] bg-ink/5">
                    <img src={im.url} alt={`${post.title} 사진 ${i + 1}`} loading="lazy" className="max-h-[560px] w-full object-contain" />
                  </a>
                ))}
              </div>
            )}
            {/* 반응 줄 — 시안대로 가운데 · 공감 · 도움돼요 · 재밌어요 (#1121) */}
            <div className="flex flex-wrap justify-center gap-2.5 pt-1.5 max-xs:grid max-xs:grid-cols-3 max-xs:gap-2" role="group" aria-label="반응">
              <LikeButton kind="LIKE" />
              <LikeButton kind="HELPFUL" />
              <LikeButton kind="FUNNY" />
            </div>
          </article>

          <Comments key={post.id} postId={post.id} say={say} onChanged={refreshMeta} />
        </div>

        <aside className="sticky top-20 hidden w-full flex-row flex-wrap gap-4 fold:flex lg:w-auto lg:max-w-[320px] lg:flex-[1_1_280px] lg:flex-col lg:flex-nowrap">
          {/* 아래로 내려온 폭에서는 두 카드가 나란히 폭을 채우고, 옆에 놓이는 폭에서는 위아래로 쌓는다 */}
          <section className={`${glass} flex flex-[1_1_240px] flex-col items-center gap-2 p-[22px] text-center !rounded-3xl lg:flex-none`}>
            <Avatar name={post.author} photo={post.authorPhoto} className="size-16 text-2xl font-black shadow-[0_0_0_4px_var(--color-surface),0_0_0_6px_var(--color-line)]" />
            <b className="break-words text-[17px]">{post.author}</b>
            {post.authorPostCount !== undefined && (
              <span className="text-[13px] text-ink-mute">
                글 {post.authorPostCount.toLocaleString('ko-KR')}
                {post.authorLikeCount !== undefined && ` · 받은 공감 ${post.authorLikeCount.toLocaleString('ko-KR')}`}
              </span>
            )}
          </section>
          {related.length > 0 && (
            <section className={`${glass} flex-[1_1_240px] p-5 !rounded-3xl lg:flex-none`}>
              <h2 className="mb-2 text-base font-black">이런 글은 어때요</h2>
              <ul>
                {related.map((p) => (
                  <li key={p.id} className="border-b border-ink/[0.06] last:border-b-0">
                    <Link to={`/posts/${p.id}`} state={{ from: back }} className="flex flex-col gap-0.5 py-2.5">
                      <span className="break-words text-[15px] font-bold">{p.title}</span>
                      <span className="text-xs text-ink-mute">
                        공감 {p.likeCount.toLocaleString('ko-KR')} · 댓글 {p.commentCount.toLocaleString('ko-KR')} · {p.author}
                      </span>
                    </Link>
                  </li>
                ))}
              </ul>
            </section>
          )}
        </aside>
      </div>

      {/* 좁은 화면에서는 아래 입력줄에 가리지 않게 */}
      <div aria-hidden="true" className="h-24 fold:hidden" />
      {asking && (
        <ConfirmDialog
          title="이 글을 지울까요?"
          text="댓글과 사진도 함께 사라지고 되돌릴 수 없어요."
          cancelLabel="그대로 두기"
          okLabel="지우기"
          busy={busy}
          error={askError}
          onCancel={() => {
            setAsking(false);
            setAskError('');
          }}
          onOk={remove}
        />
      )}
      {reporting && (
        <ReportDialog
          target={`${post.author}님의 글`}
          onSend={async (reason, detail) => {
            await reportPost(post.id, reason, detail);
          }}
          saved={restoreId.current === id ? (savedReport ?? undefined) : undefined}
          onLost={(why, text) => member && saveNote(member.loginId, reportKey, { why, text })}
          onClose={() => {
            restoreId.current = undefined;
            setReporting(false);
          }}
          onDone={(r, message) => {
            restoreId.current = undefined;
            if (!mounted.current || currentId.current !== id) return;
            dropNote(reportKey);
            setReporting(false);
            if (r === 'missing') {
              say(message ?? '글이 없어요'); // 그사이 글이 지워졌다 — 기억할 것이 없다
              return;
            }
            setReported((l) => (l.includes(post.id) ? l : [...l, post.id]));
            say(r === 'sent' ? '신고를 보냈어요' : '이미 신고했어요');
          }}
        />
      )}
      {toast && (
        <div role="status" className="toast pointer-events-none fixed inset-x-0 bottom-[calc(6rem+var(--dock))] z-20 fold:bottom-9 flex justify-center">
          <span className="rounded-[14px] bg-toast/90 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,0.25)]">{toast}</span>
        </div>
      )}
    </LikeScope>
  );
}
