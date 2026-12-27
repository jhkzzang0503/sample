import { useCallback, useEffect } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom';
import { Plus } from 'lucide-react';
import { AnswerStats, answerStats, ApiError, listBoards, listPosts, Post, QuestionStatus } from '@/api';
import { formatDate } from '@/formatDate';
import { useAuth } from '@/lib/auth';
import { parseCount } from '@/lib/author';
import { QUESTION_BOARD, questionStatus } from '@/lib/board';
import { pageItems } from '@/lib/text';
import { cn } from '@/lib/utils';
import { useScrollMemory } from '@/lib/scroll';
import { Avatar } from '@/components/Avatar';
import { Button } from '@/components/ui/button';
import { Hero } from '@/components/Hero';
import { BoardTabs } from '@/components/BoardTabs';
import { Notice } from '@/components/Notice';

type Data = { board: number | null; status: QuestionStatus | undefined; page: number; posts: Post[]; totalPages: number; totalElements: number };
// 쪽 번호가 너무 크면 서버 · 계산이 못 다루니 여기서 자른다 — 넘으면 마지막 쪽으로 돌아가게 된다.
const PAGE_CAP = 1_000_000;
// 쪽 단추 — 시안: 44px 칸 · 둥근 모서리 12
const pg = 'inline-flex h-11 min-w-11 items-center justify-center rounded-xl px-2';

/** 목록 — 쪽 번호는 주소(?page=2, 1부터)에 둬서 뒤로 가기 · 새로 고침에도 그 쪽이 유지된다. */
export default function PostListPage() {
  const [params] = useSearchParams();
  const location = useLocation();
  const navigate = useNavigate();
  // 게시판의 「쓸 수 있는지」처럼 회원마다 다른 값이 있어 key 에 회원 아이디를 넣는다 (lib/query.ts 의 규칙)
  const me = useAuth().member?.loginId;
  const page = Math.max(0, (parseCount(params.get('page'), PAGE_CAP) ?? 1) - 1);
  // 게시판은 주소(?board=)에 둔다 — 새로 고침 · 뒤로 가기에서 유지된다. 없으면 전체.
  const boardParam = params.get('board');
  const board = parseCount(boardParam);
  const badBoard = boardParam !== null && board === null; // 숫자가 아닌 주소 — 글을 받지 않는다

  const boardsQuery = useQuery({ queryKey: ['boards', me], queryFn: listBoards });
  const boards = boardsQuery.data ?? null;
  const boardsError = boardsQuery.isError && !boardsQuery.isFetching ? boardsQuery.error.message : '';
  // 질문 게시판의 거르기 (#1117) — 「답 기다림」은 해결 안 된 글 전부. 질문 게시판이 아니면 쓰지 않는다.
  const current = boards?.find((b) => b.id === board);
  const isQuestion = current?.name === QUESTION_BOARD;
  const statusParam = params.get('status');
  const wanted: QuestionStatus | undefined = statusParam === 'waiting' || statusParam === 'solved' ? statusParam : undefined;
  const status = isQuestion ? wanted : undefined;
  // 거르는 주소인데 게시판 목록이 아직 없으면 질문 게시판인지 몰라 글을 받지 않고 기다린다
  const waitBoards = wanted !== undefined && board !== null && boards === null;

  // 글 목록 — 게시판 · 거르기 · 쪽이 key 다. key 가 바뀌면 늦게 온 옛 응답은 옛 key 에 들어가 이 목록을 덮지 못한다.
  const postsQuery = useQuery({
    queryKey: ['posts', me, board, status, page],
    queryFn: async (): Promise<Data> => {
      const r = await listPosts(page, undefined, board ?? undefined, status);
      return { board, status, page, posts: r.content, totalPages: r.totalPages, totalElements: r.totalElements };
    },
    enabled: !badBoard && !waitBoards,
    // 같은 게시판 · 같은 거르기에서 쪽만 넘길 때만 앞 쪽을 둔다(빈 화면이 번쩍이지 않게) — 다른 게시판의 자료는 새 게시판 것처럼 보이지 않게 두지 않는다
    placeholderData: (prev, prevQuery) => (prev && prev.board === board && prev.status === status && prevQuery?.queryKey[1] === me ? prev : undefined),
  });
  const failed = postsQuery.isError && !postsQuery.isFetching ? postsQuery.error : null; // 「다시 시도」로 다시 받는 동안은 안내를 내린다
  const missing = badBoard || (failed instanceof ApiError && failed.status === 404); // 없는 · 숨긴 게시판
  const error = failed && !missing ? failed.message : '';

  const go = useCallback(
    (p: number, replace = false) => {
      const q = new URLSearchParams();
      if (board !== null) q.set('board', String(board));
      if (status) q.set('status', status);
      if (p > 0) q.set('page', String(p + 1));
      const s = q.toString();
      navigate(s ? `/boards?${s}` : '/boards', { replace });
    },
    [board, status, navigate],
  );
  // 거르기를 바꾸면 1쪽부터
  const filterTo = (next: QuestionStatus | undefined) => {
    const q = new URLSearchParams();
    if (board !== null) q.set('board', String(board));
    if (next) q.set('status', next);
    const s = q.toString();
    navigate(s ? `/boards?${s}` : '/boards');
  };

  // 마지막 쪽을 넘으면(글을 지워 쪽이 줄었을 때) 마지막 쪽으로 돌아간다.
  // 받아 둔 빈 쪽은 믿지 않는다 — 그 사이 글이 늘어 그 쪽이 생겼을 수 있으니, 다시 받기가 끝난 뒤에만 넘었다고 본다(그동안은 목록 자리를 비워 둔다)
  const got = postsQuery.isPlaceholderData ? undefined : postsQuery.data;
  const beyond = got !== undefined && got.posts.length === 0 && got.totalPages > 0 && page >= got.totalPages;
  const past = beyond && !postsQuery.isFetching;
  const lastPage = (got?.totalPages ?? 1) - 1;
  useEffect(() => {
    if (past) go(lastPage, true);
  }, [past, go, lastPage]);

  // 공지 게시판 = 「관리자만 쓰는」 게시판 (이름으로 알아보지 않는다). 최신 글 1건만 가져온다. 불러오지 못하면 그 줄만 없다 — 목록은 그대로
  const noticeBoard = boards?.find((b) => b.adminOnly)?.id ?? null;
  const noticeQuery = useQuery({
    queryKey: ['posts', me, 'notice', noticeBoard],
    queryFn: async () => (await listPosts(0, 1, noticeBoard ?? undefined)).content[0] ?? null,
    enabled: noticeBoard !== null,
  });
  const notice = noticeQuery.data ?? null;

  // 질문 게시판 위 안내 띠의 숫자 — 못 받으면 띠의 숫자만 감춘다
  // 글 목록을 다시 받을 때(쪽 · 거르기 · 다시 시도 · 이 화면에 다시 들어올 때)마다 숫자도 다시 받는다 — 숫자가 목록과 어긋나지 않게(그래서 key 에 쪽 · 거르기가 있다)
  const statsOn = isQuestion && board !== null;
  const statsQuery = useQuery({
    queryKey: ['answer-stats', me, board, page, status],
    queryFn: async () => ({ board, stats: await answerStats(board as number) }),
    enabled: statsOn,
    // 같은 게시판에서 쪽 · 거르기만 바뀔 때는 앞 숫자를 둔다 — 다른 게시판의 숫자가 이 목록 옆에 남지 않게
    placeholderData: (prev, prevQuery) => (prev && prev.board === board && prevQuery?.queryKey[1] === me ? prev : undefined),
  });
  const stats = statsOn && !statsQuery.isError ? (statsQuery.data?.stats ?? null) : null;

  // 글 목록 「다시 시도」 — 공지 줄 · 숫자도 함께 다시 받는다
  const retry = () => {
    void postsQuery.refetch();
    if (noticeBoard !== null) void noticeQuery.refetch();
    if (statsOn) void statsQuery.refetch();
  };

  // 쪽을 넘기는 동안은 앞 쪽의 목록을 흐리게 두어 빈 화면이 번쩍이지 않게 한다 (오류가 나면 자료가 없어 보이지 않는다)
  const shown = postsQuery.data !== undefined && !beyond && !missing ? postsQuery.data : null;
  const loading = shown !== null && shown.page !== page;
  const from = location.pathname + location.search;
  useScrollMemory(shown !== null && !loading); // 글을 보고 뒤로 오면 보던 자리에서 이어진다 (#1243)
  // 공지 게시판을 보고 있으면 겹치므로 감춘다
  const noticeShown = notice !== null && !missing && board !== noticeBoard;
  const card = noticeShown || (shown !== null && (shown.posts.length > 0 || !loading));

  return (
    <>
      {/* 게시판을 고르면 그 이름 · 한 줄 소개, 전체는 인사말 */}
      {board === null || missing ? (
        <Hero title="오늘은 어떤 이야기가 있을까요?" sub="이야기를 나누고 글을 남겨 보세요." />
      ) : (
        <Hero
          eyebrow={current?.name}
          title={current?.intro || undefined}
          sub={isQuestion ? '답이 달리면 알림으로 알려 드려요. 도움이 된 답에는 「해결」을 눌러 주세요.' : undefined}
          aside={isQuestion && stats ? <QuestionStats stats={stats} /> : undefined}
        />
      )}

      {boards && <BoardTabs boards={boards} current={missing ? -1 : board} />}

      {missing && <Notice title="게시판이 없습니다" detail="없는 게시판이거나 주소가 잘못되었습니다." />}

      {!missing && (
        <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
          {isQuestion && (
            <div role="group" aria-label="상태" className="inline-flex gap-0.5 rounded-[14px] bg-surface/70 p-1">
              {(
                [
                  ['전체', undefined, stats?.total],
                  ['답 기다림', 'waiting', stats ? stats.total - stats.solved : undefined],
                  ['해결', 'solved', stats?.solved],
                ] as const
              ).map(([label, value, n]) => (
                <button
                  key={label}
                  type="button"
                  aria-pressed={status === value}
                  onClick={() => filterTo(value)}
                  className={cn(
                    'h-[38px] rounded-[10px] px-3.5 text-sm',
                    status === value ? 'bg-raised font-extrabold text-ink shadow-[0_2px_8px_rgba(0,0,0,0.08)]' : 'text-ink-sub',
                  )}
                >
                  {label} {n !== undefined && <span className="text-xs opacity-80">{n.toLocaleString('ko-KR')}</span>}
                </button>
              ))}
            </div>
          )}
          <p className="text-sm text-ink-mute">{shown ? `${board === null ? '전체' : (boards?.find((b) => b.id === board)?.name ?? '')} ${shown.totalElements}건` : ''}</p>
          {/* 게시판에서 글쓰기를 누르면 그 게시판이 골라져 있다 — 시안의 그림자 있는 그라데이션 단추. 휴대폰(xs 미만)은 떠 있는 글쓰기 단추가 대신한다 — 두 번 나오지 않게(#1128) */}
          {/* 쓸 수 없는 게시판(공지 등)에서는 글쓰기 단추를 보이지 않는다 (#1243) */}
          {!(current && !current.writable) && (
            <Link
              to={board !== null ? `/write?board=${board}` : '/write'}
              className="ml-auto inline-flex h-[46px] items-center gap-2 rounded-[14px] max-xs:hidden bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)] px-5 text-[15px] font-extrabold text-white shadow-[0_10px_24px_#5b5bf755]"
            >
              <Plus size={17} strokeWidth={2.6} aria-hidden="true" />
              {isQuestion ? '질문하기' : '글쓰기'}
            </Link>
          )}
        </div>
      )}

      {boardsError && (
        <div className="mb-3 flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
          <span className="min-w-0 flex-1 break-words">{boardsError}</span>
          <Button variant="outline" size="sm" onClick={() => void boardsQuery.refetch()}>
            다시 시도
          </Button>
        </div>
      )}
      {error && (
        <div className="mb-3 flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
          <span className="min-w-0 flex-1 break-words">{error}</span>
          <Button variant="outline" size="sm" onClick={retry}>
            다시 시도
          </Button>
        </div>
      )}
      {/* 처음 받는 동안(#1287) — 게시판 목록을 못 받아 글을 기다리기만 하는 때는 위의 안내만 */}
      {!missing && !error && !shown && !(boardsError && waitBoards) && <p className="py-10 text-center text-sm text-ink-mute">불러오는 중…</p>}
      {card && (
        <section aria-busy={loading} className={cn('glass-card overflow-hidden transition-opacity', loading && 'opacity-60')}>
          {/* 공지 게시판의 최신 글 한 줄 — 누르면 그 글로 간다 */}
          {noticeShown && (
            <Link to={`/posts/${notice.id}`} state={{ from }} className="flex items-center gap-3 border-b border-ink/[0.06] bg-[rgba(240,68,82,0.06)] px-4 py-3.5 xs:px-[22px]">
              <span className="shrink-0 rounded-[9px] bg-[#ffeef0] px-[9px] py-1 text-xs font-extrabold text-[#c92a3a]">공지</span>
              <span className="min-w-0 flex-1 truncate text-[15px] font-bold">{notice.title}</span>
              <span className="hidden shrink-0 text-[13px] text-ink-mute xs:inline">{notice.author}</span>
            </Link>
          )}
          {shown && shown.posts.length === 0 && !loading && (
            <div className="flex flex-col items-center gap-2.5 px-6 py-14 text-center">
              <svg aria-hidden="true" width="64" height="64" viewBox="0 0 64 64">
                <circle cx="28" cy="28" r="18" fill="none" stroke="#c9ced8" strokeWidth="6" />
                <path d="M42 42l12 12" stroke="#c9ced8" strokeWidth="6" strokeLinecap="round" />
              </svg>
              <span className="text-base font-extrabold">{status ? '맞는 질문이 아직 없어요' : '아직 글이 없어요'}</span>
              <span className="text-sm text-ink-mute">{status ? '다른 상태를 골라 보세요' : '처음으로 글을 남기면 동료들이 읽어 줄 거예요'}</span>
            </div>
          )}
          {shown && shown.posts.length > 0 && (
            // key — 게시판이나 쪽이 바뀌면 줄이 다시 차례로 올라온다
            <ul key={`${shown.board}-${shown.page}`}>
              {shown.posts.map((p, i) => (
                <li key={p.id} className="border-b border-ink/[0.06] last:border-b-0">
                  <Link
                    to={`/posts/${p.id}`}
                    state={{ from }}
                    style={{ animationDelay: `${i * 50}ms` }}
                    className="row rise flex items-center gap-4 px-4 py-3.5 xs:px-[22px] xs:py-4"
                  >
                    {isQuestion && <QuestionBadge post={p} />}
                    <span className="flex min-w-0 flex-1 flex-col gap-1.5">
                      <span className="truncate text-base font-bold tracking-[-0.01em]">{p.title}</span>
                      <span className="flex min-w-0 flex-wrap items-center gap-1.5 text-[13px] text-ink-mute" title={formatDate(p.createdAt).full}>
                        <Avatar name={p.author} photo={p.authorPhoto} className="size-5 text-[11px]" />
                        {board === null && <span className="rounded-md bg-ink/5 px-1.5 py-px text-xs font-bold text-ink-sub">{p.boardName}</span>}
                        <span className="min-w-0 break-words">
                          {p.author} · {formatDate(p.createdAt).short}
                        </span>
                        {!!p.imageCount && (
                          <span className="inline-flex items-center gap-1 text-xs font-bold text-good">
                            <svg
                              aria-hidden="true"
                              width="14"
                              height="14"
                              viewBox="0 0 24 24"
                              fill="none"
                              stroke="currentColor"
                              strokeWidth="2.2"
                              strokeLinecap="round"
                              strokeLinejoin="round"
                            >
                              <rect x="3" y="5" width="18" height="14" rx="3" />
                              <circle cx="9" cy="10" r="1.6" />
                              <path d="M21 16l-5-5-8 8" />
                            </svg>
                            사진 {p.imageCount}장
                          </span>
                        )}
                      </span>
                    </span>
                  </Link>
                </li>
              ))}
            </ul>
          )}
        </section>
      )}

      {shown && shown.totalPages > 0 && (
        <nav aria-label="쪽" className="mt-5 flex flex-wrap items-center justify-center gap-1.5 text-sm">
          <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page === 0} onClick={() => go(page - 1)}>
            이전
          </button>
          {pageItems(page, shown.totalPages).map((it, i) =>
            it === '…' ? (
              <span key={`gap${i}`} className="px-1 text-ink-mute">
                …
              </span>
            ) : (
              <button
                key={it}
                type="button"
                className={cn(pg, it === page ? 'pointer-events-none bg-ink font-extrabold text-on-ink' : 'bg-surface/70')}
                aria-current={it === page ? 'page' : undefined}
                onClick={() => go(it)}
              >
                {it + 1}
              </button>
            ),
          )}
          <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page >= shown.totalPages - 1} onClick={() => go(page + 1)}>
            다음
          </button>
        </nav>
      )}
    </>
  );
}

/** 질문 게시판 줄 앞의 상태 칸 — 답변 수와 「답 기다림 · 답변 · 해결」 (시안). */
function QuestionBadge({ post }: { post: Post }) {
  const st = questionStatus(post);
  return (
    <span
      className="flex h-[54px] w-[66px] shrink-0 flex-col items-center justify-center rounded-[14px] font-extrabold"
      style={{ backgroundColor: st.bg, color: st.fg }}
      title={`답변 ${post.answerCount}개`}
    >
      <span className="text-lg leading-[1.1]">{post.answerCount.toLocaleString('ko-KR')}</span>
      <span className="text-[11px]">{st.label}</span>
    </span>
  );
}

const minutesText = (m: number) => (m < 60 ? `${m}분` : m < 60 * 24 ? `${Math.round(m / 60)}시간` : `${Math.round(m / (60 * 24))}일`);

/** 질문 게시판 위 안내 띠의 숫자 — 해결률과 첫 답까지 걸린 시간 (시안) */
function QuestionStats({ stats }: { stats: AnswerStats }) {
  const box = 'min-w-[84px] rounded-[18px] bg-surface/80 px-[18px] py-3.5 text-center';
  return (
    <>
      <div className={box}>
        <div className="text-2xl font-black">{stats.total === 0 ? '-' : `${stats.solvedPercent}%`}</div>
        <div className="text-xs text-gold-deep">해결률</div>
      </div>
      <div className={box}>
        <div className="text-2xl font-black">{stats.firstAnswerMinutes === null ? '-' : minutesText(stats.firstAnswerMinutes)}</div>
        <div className="text-xs text-gold-deep">첫 답까지</div>
      </div>
    </>
  );
}
