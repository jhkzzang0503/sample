import { useEffect, useRef, useState } from 'react';
import { Link, useLocation, useSearchParams } from 'react-router-dom';
import { Home, HomeCard, HomeSort, getHome, getHomePosts } from '@/api';
import { formatAgo, formatDate, seoulHour } from '@/formatDate';
import { boardDot, boardTone } from '@/lib/board';
import { useAuth } from '@/lib/auth';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { Button } from '@/components/ui/button';
import { LikeButton } from '@/components/LikeButton';
import { LikeScope, whenReactionsSettled } from '@/components/LikeScope';
import { NewPostsNotice } from '@/components/NewPostsNotice';
import { useNewPosts } from '@/lib/newPosts';

const GRAD = 'bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)]';
const SORTS: { key: HomeSort; label: string }[] = [
  { key: 'popular', label: '인기' },
  { key: 'latest', label: '최신' },
  { key: 'comments', label: '댓글 많은' },
];
const glass = 'rounded-[20px] border border-edge/90 bg-surface/75 backdrop-blur-[18px] xs:rounded-[22px]';

/** 시각에 맞는 인사 — 아침 · 낮 · 저녁(시안의 「좋은 아침이에요」) */
function greeting(hour: number) {
  if (hour >= 5 && hour < 11) return '좋은 아침이에요';
  if (hour >= 11 && hour < 17) return '좋은 오후예요';
  if (hour >= 17 && hour < 22) return '좋은 저녁이에요';
  return '늦은 시간이네요';
}

/** 숫자가 0 에서 올라온다(시안: 1.6초 · 천천히 멈춤). 움직임 줄이기를 켠 사람은 바로 그 숫자. */
function useCountUp(active: boolean): number {
  const [k, setK] = useState(0);
  useEffect(() => {
    if (!active) {
      setK(0);
      return;
    }
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      setK(1);
      return;
    }
    let raf = 0;
    const t0 = performance.now();
    const step = (now: number) => {
      const p = Math.min(1, (now - t0) / 1600);
      setK(1 - Math.pow(1 - p, 3));
      if (p < 1) raf = requestAnimationFrame(step);
    };
    raf = requestAnimationFrame(step);
    return () => cancelAnimationFrame(raf);
  }, [active]);
  return k;
}

type Feed = { sort: HomeSort; posts: HomeCard[]; latestId: number };

/**
 * 홈 — 확정 시안의 홈 (#1122). 인사 카드 · 글쓰기 상자 · 정렬(인기 · 최신 · 댓글 많은) · 글 카드 · 게시판 바로가기 · 이번 주 내 활동 · 공지.
 * 정렬은 주소(?sort=)에 둔다 — 글을 보고 뒤로 오면 그대로다. 글 카드의 순서는 다시 불러올 때만 바뀐다(공감을 눌러도 줄이 튀지 않는다).
 */
export default function HomePage() {
  const { member } = useAuth();
  const location = useLocation();
  const [params] = useSearchParams();
  const sortParam = params.get('sort');
  const sort: HomeSort = sortParam === 'latest' || sortParam === 'comments' ? sortParam : 'popular';
  const [hour] = useState(() => seoulHour()); // 보는 PC 의 시간대가 아니라 서울의 시(時)

  const [home, setHome] = useState<Home | null>(null);
  const [homeError, setHomeError] = useState('');
  const [homeTick, setHomeTick] = useState(0);
  const [feed, setFeed] = useState<Feed | null>(null);
  const [feedError, setFeedError] = useState('');
  const [feedTick, setFeedTick] = useState(0);
  const [toast, setToast] = useState('');
  const toastTimer = useRef<number | undefined>(undefined);
  useEffect(() => () => window.clearTimeout(toastTimer.current), []);
  const say = (text: string) => {
    window.clearTimeout(toastTimer.current);
    setToast(text);
    toastTimer.current = window.setTimeout(() => setToast(''), 2200);
  };

  // 위쪽 숫자 · 게시판 · 공지 — 화면을 떠난 뒤 온 답은 버린다
  useEffect(() => {
    let alive = true;
    setHomeError('');
    getHome()
      .then((r) => alive && setHome(r))
      .catch((e) => alive && setHomeError(e.message));
    return () => {
      alive = false;
    };
  }, [homeTick]);

  // 글 — 정렬을 빠르게 바꿔도 마지막으로 고른 정렬의 답만 보인다(앞 요청의 늦은 답은 버린다). 정렬이 바뀌면 옛 목록은 비운다.
  // 방금 누른 공감이 아직 서버로 가는 중이면 그것이 끝난 뒤에 목록을 요청한다(오래 걸리면 3초까지만) — 받은 목록이 곧 서버 상태다. 기다리는 동안은 뼈대.
  useEffect(() => {
    let alive = true;
    setFeedError('');
    setFeed(null);
    whenReactionsSettled()
      .then(() => (alive ? getHomePosts(sort) : null))
      .then((r) => alive && r && setFeed({ sort, posts: r.posts, latestId: r.latestId }))
      .catch((e) => alive && setFeedError(e.message));
    return () => {
      alive = false;
    };
  }, [sort, feedTick]);

  const shown = feed !== null && feed.sort === sort ? feed : null;
  const from = location.pathname + location.search;
  // 새 글 알림 (#1123) — 누르면 지금 목록 맨 위에 더하고 「오늘 새 글」도 그만큼 올린다
  const news = useNewPosts(shown, `${sort}-${feedTick}`, (added) => {
    setFeed((f) => f && { ...f, posts: [...added, ...f.posts] });
    // 「오늘 새 글」과 게시판 바로가기의 글 수(전체는 게시판 합)도 더한 만큼 올린다 — 서버를 다시 부르지 않는다
    setHome(
      (h) =>
        h && {
          ...h,
          today: { ...h.today, posts: h.today.posts + added.length },
          boards: h.boards.map((b) => ({ ...b, count: b.count + added.filter((p) => p.boardId === b.id).length })),
        },
    );
  });
  const k = useCountUp(home !== null);
  const n = (v: number) => Math.round(v * k).toLocaleString('ko-KR');
  const total = home?.boards.reduce((s, b) => s + b.count, 0) ?? 0;
  const dot = (name: string) => (name === '공지' ? '#f04452' : boardDot(name));
  const sortTo = (s: HomeSort) => (s === 'popular' ? '/' : `/?sort=${s}`);

  const boardPills = home && (
    <nav aria-label="게시판 바로가기" className="-my-0.5 flex gap-2 overflow-x-auto py-0.5 [scrollbar-width:none] lg:hidden [&::-webkit-scrollbar]:hidden">
      <Link to="/boards" className="inline-flex h-[38px] shrink-0 items-center rounded-[19px] bg-ink px-4 text-sm font-extrabold text-on-ink">
        전체
      </Link>
      {home.boards.map((b) => (
        <Link key={b.id} to={`/boards?board=${b.id}`} className="inline-flex h-[38px] shrink-0 items-center gap-1.5 rounded-[19px] bg-surface/80 px-4 text-sm">
          <span className="size-2 rounded-full" style={{ backgroundColor: dot(b.name) }} />
          {b.name}
        </Link>
      ))}
    </nav>
  );

  return (
    <div className="flex flex-col gap-3 xs:gap-4">
      {/* 인사 카드 — 시안: 그라데이션 · 둥둥 뜨는 그림 · 오늘 새 글 · 댓글 */}
      <section
        className={cn(
          'relative overflow-hidden rounded-3xl px-[22px] py-5 text-white shadow-[0_14px_30px_#5b5bf755] xs:rounded-[28px] xs:px-8 xs:py-[30px] xs:shadow-[0_20px_50px_#5b5bf755] xs:min-h-[176px]',
          GRAD,
        )}
      >
        <svg
          aria-hidden="true"
          width="300"
          height="210"
          viewBox="0 0 300 210"
          className="float-home absolute -bottom-[18px] -right-1.5 origin-bottom-right scale-[.7] opacity-30 xs:scale-100 xs:opacity-100"
        >
          <defs>
            <linearGradient id="hb1" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" stopColor="#ffffff" />
              <stop offset="1" stopColor="#dfe3ff" />
            </linearGradient>
            <linearGradient id="hb2" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" stopColor="#ffb4c6" />
              <stop offset="1" stopColor="#ff5c8a" />
            </linearGradient>
            <linearGradient id="hb3" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="#ffe58a" />
              <stop offset="1" stopColor="#ffb02e" />
            </linearGradient>
          </defs>
          <ellipse cx="170" cy="196" rx="110" ry="10" fill="rgba(0,0,0,0.15)" />
          <rect x="118" y="26" width="150" height="74" rx="26" fill="rgba(255,255,255,0.22)" />
          <circle cx="160" cy="63" r="7" fill="#ffffff" />
          <circle cx="193" cy="63" r="7" fill="#ffffff" />
          <circle cx="226" cy="63" r="7" fill="#ffffff" />
          <rect x="58" y="104" width="150" height="72" rx="26" fill="url(#hb1)" />
          <path d="M84 104l-4 26 22-18z" fill="url(#hb1)" />
          <path d="M86 132h80M86 150h48" stroke="#5b5bf7" strokeWidth="8" strokeLinecap="round" />
          <path d="M248 150c-10-12-30-2-22 14 5 10 22 20 22 20s17-10 22-20c8-16-12-26-22-14z" fill="url(#hb2)" />
          <path d="M44 48l6 13 14 2-10 10 2 14-12-7-12 7 2-14-10-10 14-2z" fill="url(#hb3)" />
          <circle cx="284" cy="24" r="5" fill="#ffffff" opacity="0.7" />
          <circle cx="26" cy="140" r="4" fill="#ffffff" opacity="0.6" />
        </svg>
        <div className="relative max-w-[360px]">
          <p className="mb-1 text-[13px] opacity-90 xs:mb-1.5 xs:text-sm xs:font-medium">
            {member ? `${member.nickname}님, ` : ''}
            {greeting(hour)}
          </p>
          <h1 className="m-0 text-[22px] font-black leading-[1.35] tracking-[-0.03em] xs:text-[30px] xs:leading-[1.32]">
            오늘 동료들은
            <br />
            무슨 이야기를 할까요?
          </h1>
          {home && (
            <div className="mt-3 flex flex-wrap gap-x-3.5 gap-y-2 text-xs xs:mt-4 xs:gap-x-[18px] xs:text-[13px]">
              <span>
                <b className="text-base font-black xs:text-lg">{n(home.today.posts)}</b> <span className="xs:hidden">새 글</span>
                <span className="hidden xs:inline">오늘 새 글</span>
              </span>
              <span>
                <b className="text-base font-black xs:text-lg">{n(home.today.comments)}</b> 댓글
              </span>
            </div>
          )}
        </div>
      </section>

      {homeError && (
        <div role="alert" className="flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
          <span className="min-w-0 flex-1 break-words">{homeError}</span>
          <Button variant="outline" size="sm" onClick={() => setHomeTick((t) => t + 1)}>
            다시 시도
          </Button>
        </div>
      )}

      {boardPills}

      <div className="flex flex-col gap-3 xs:gap-4 lg:flex-row lg:items-start lg:gap-6">
        <div className="flex min-w-0 flex-1 flex-col gap-3 xs:gap-4">
          {/* 글쓰기 상자 — 누르면 글쓰기 화면으로. 휴대폰에서는 감추고 위 메뉴의 「글쓰기」를 쓴다(떠 있는 글쓰기 단추가 생기면 그것이 대신한다 · #1189) */}
          <section className={cn(glass, 'hidden flex-wrap items-center gap-2.5 px-4 py-3.5 xs:flex')}>
            <Avatar name={member?.nickname ?? '?'} photo={member?.photo} className="size-10 text-base" />
            <Link
              to="/write"
              aria-label="무슨 이야기를 나눠 볼까요? 새 글 쓰기"
              className="flex h-11 min-w-[220px] flex-1 items-center rounded-[14px] bg-ink/[0.045] px-4 text-[15px] text-ink-mute"
            >
              무슨 이야기를 나눠 볼까요?
            </Link>
            <Link to="/write" className="inline-flex h-10 items-center gap-1.5 rounded-xl bg-ink/[0.045] px-3 text-sm text-ink-sub">
              <svg aria-hidden="true" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="#00b386" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                <rect x="3" y="5" width="18" height="14" rx="3" />
                <circle cx="9" cy="10" r="1.6" />
                <path d="M21 16l-5-5-8 8" />
              </svg>
              사진
            </Link>
            <Link to="/write" className={cn('inline-flex h-10 items-center rounded-xl px-[18px] text-sm font-extrabold text-white shadow-[0_6px_16px_#5b5bf755]', GRAD)}>
              글쓰기
            </Link>
          </section>

          <NewPostsNotice news={news} />
          <div ref={news.topRef} tabIndex={-1} className="flex scroll-mt-32 flex-wrap items-center justify-between gap-3 px-1 pt-1 outline-none">
            <h2 className="m-0 text-xl font-black tracking-[-0.03em] xs:text-[21px]">지금 뜨는 글</h2>
            <div role="group" aria-label="정렬" className="inline-flex rounded-xl border border-ink/[0.08] bg-ink/[0.045] p-[3px]">
              {SORTS.map((s) => (
                <Link
                  key={s.key}
                  to={sortTo(s.key)}
                  replace
                  aria-current={sort === s.key ? 'true' : undefined}
                  className={cn(
                    'inline-flex h-[34px] items-center rounded-[9px] px-3.5 text-sm transition-colors',
                    sort === s.key ? 'bg-raised font-extrabold text-ink shadow-[0_2px_8px_rgba(0,0,0,0.12)]' : 'text-ink-sub',
                  )}
                >
                  {s.label}
                </Link>
              ))}
            </div>
          </div>

          {feedError && (
            <div role="alert" className="flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
              <span className="min-w-0 flex-1 break-words">{feedError}</span>
              <Button variant="outline" size="sm" onClick={() => setFeedTick((t) => t + 1)}>
                다시 시도
              </Button>
            </div>
          )}

          {/* 불러오는 동안의 뼈대 */}
          {shown === null && !feedError && (
            <div aria-busy="true" aria-label="글을 불러오는 중" className="flex flex-col gap-3 xs:gap-4">
              {[0, 1, 2].map((i) => (
                <div key={i} className={cn(glass, 'flex flex-col gap-3 px-[18px] py-4 xs:px-6 xs:py-[22px]')}>
                  <div className="flex items-center gap-2.5">
                    <div className="shim size-[38px] rounded-full" />
                    <div className="shim h-3.5 w-[140px] rounded-[7px]" />
                  </div>
                  <div className="shim h-5 w-[70%] rounded-lg" />
                  <div className="shim h-3.5 w-full rounded-[7px]" />
                  <div className="shim h-3.5 w-[85%] rounded-[7px]" />
                </div>
              ))}
            </div>
          )}

          {shown !== null && shown.posts.length === 0 && (
            <section className={cn(glass, 'flex flex-col items-center gap-2.5 px-6 py-14 text-center')}>
              <svg aria-hidden="true" width="64" height="64" viewBox="0 0 64 64">
                <circle cx="28" cy="28" r="18" fill="none" stroke="#c9ced8" strokeWidth="6" />
                <path d="M42 42l12 12" stroke="#c9ced8" strokeWidth="6" strokeLinecap="round" />
              </svg>
              <span className="text-base font-extrabold">{sort === 'latest' ? '아직 글이 없어요' : '최근 7일 동안 올라온 글이 없어요'}</span>
              <span className="text-sm text-ink-mute">{sort === 'latest' ? '처음으로 글을 남기면 동료들이 읽어 줄 거예요' : '「최신」에서 이전 글을 볼 수 있어요'}</span>
              <Link to="/write" className={cn('mt-2 inline-flex h-10 items-center rounded-xl px-[18px] text-sm font-extrabold text-white', GRAD)}>
                글쓰기
              </Link>
            </section>
          )}

          {shown !== null && shown.posts.length > 0 && (
            // key — 정렬이 바뀌거나 다시 불러오면 카드가 다시 차례로 올라온다. 순서는 이때만 바뀐다.
            <div key={`${shown.sort}-${feedTick}`} className="flex flex-col gap-3 xs:gap-4">
              {shown.posts.map((p, i) => {
                const tone = boardTone(p.boardName);
                return (
                  <LikeScope
                    key={p.id}
                    postId={p.id}
                    initial={{ my: p.myReaction, LIKE: p.likeCount, HELPFUL: 0, FUNNY: 0 }}
                    onFailed={say} // 이 카드가 사라진 뒤에 실패해도 알린다
                  >
                    <article
                      style={{ animationDelay: `${i * 70}ms` }}
                      className={cn(glass, 'lift flex flex-col gap-2 px-[18px] py-4 xs:gap-3 xs:px-6 xs:py-[22px]', news.cardClass(p.id))}
                    >
                      <div className="flex items-center gap-2 xs:gap-2.5">
                        <Avatar name={p.author} photo={p.authorPhoto} className="size-8 text-[13px] xs:size-[38px] xs:text-[15px]" />
                        <span className="flex min-w-0 flex-col">
                          <span className="truncate text-[13px] font-bold xs:text-sm">
                            {p.author}
                            <span className="font-normal text-ink-mute xs:hidden"> · {formatAgo(p.createdAt)}</span>
                          </span>
                          <span className="hidden text-xs text-ink-mute xs:block" title={formatDate(p.createdAt).full}>
                            {formatAgo(p.createdAt)}
                          </span>
                        </span>
                        <span className="ml-auto shrink-0 rounded-lg px-2 py-1 text-[11px] font-extrabold xs:rounded-[10px] xs:px-2.5 xs:py-[5px] xs:text-xs" style={tone}>
                          {p.boardName}
                        </span>
                      </div>
                      <Link
                        to={`/posts/${p.id}`}
                        state={{ from }}
                        className="text-base font-extrabold leading-[1.4] tracking-[-0.02em] hover:underline xs:text-lg xs:leading-[1.45]"
                      >
                        {p.title}
                      </Link>
                      {p.preview && <p className="m-0 line-clamp-2 text-sm leading-[1.6] text-ink-sub xs:text-[15px] xs:leading-[1.65]">{p.preview}</p>}
                      <div className="flex items-center gap-1 xs:border-t xs:border-ink/[0.08] xs:pt-2.5">
                        <LikeButton kind="LIKE" size="card" />
                        <Link
                          to={`/posts/${p.id}`}
                          state={{ from }}
                          aria-label={`댓글 ${p.commentCount.toLocaleString('ko-KR')}`}
                          className="inline-flex h-11 items-center gap-1.5 rounded-xl px-2.5 text-sm font-bold text-ink-sub"
                        >
                          <svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round">
                            <path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z" />
                          </svg>
                          {p.commentCount.toLocaleString('ko-KR')}
                        </Link>
                        <span className="ml-auto hidden text-[13px] text-ink-mute xs:inline">조회 {p.viewCount.toLocaleString('ko-KR')}</span>
                      </div>
                    </article>
                  </LikeScope>
                );
              })}
              <Button asChild variant="outline" className="self-center">
                <Link to="/boards">게시판에서 더 보기</Link>
              </Button>
            </div>
          )}
        </div>

        {/* 오른쪽 칸 — 공통 왼쪽 메뉴와 겹쳐 폭이 모자라 시안의 양옆 상자를 한 칸에 모았다. 넓은 화면에서만 옆에 서고, 좁으면 글 아래로 내려온다. */}
        <aside className="flex flex-col gap-3 xs:gap-4 lg:w-[300px] lg:shrink-0">
          {home && (
            <section aria-label="게시판 바로가기" className={cn(glass, 'hidden flex-col gap-0.5 p-3 lg:flex')}>
              <span className="px-3 pb-2 pt-1.5 text-xs font-bold tracking-[0.06em] text-ink-mute">게시판</span>
              <Link to="/boards" className="flex h-11 items-center gap-2.5 rounded-xl bg-surface/80 px-3 text-[15px] font-extrabold">
                <span className="size-2.5 rounded-full bg-accent shadow-[0_0_0_3px_#5b5bf740]" />
                전체
                <span className="ml-auto text-xs font-bold">{total.toLocaleString('ko-KR')}</span>
              </Link>
              {home.boards.map((b) => (
                <Link
                  key={b.id}
                  to={`/boards?board=${b.id}`}
                  className="flex h-11 items-center gap-2.5 rounded-xl px-3 text-[15px] text-ink-sub transition-colors hover:bg-surface/70"
                >
                  <span className="size-2.5 rounded-full" style={{ backgroundColor: dot(b.name) }} />
                  {b.name}
                  <span className="ml-auto text-xs font-bold text-ink-mute">{b.count.toLocaleString('ko-KR')}</span>
                </Link>
              ))}
            </section>
          )}

          <div className="grid gap-3 xs:grid-cols-2 xs:gap-4 lg:grid-cols-1">
            <section className={cn(glass, 'flex flex-col gap-3 p-[18px]')}>
              <span className="text-[13px] font-bold">이번 주 내 활동</span>
              {home ? (
                <div className="grid grid-cols-3 gap-1.5 text-center">
                  {[
                    ['글', home.week.posts],
                    ['댓글', home.week.comments],
                    ['받은 공감', home.week.likes],
                  ].map(([label, v]) => (
                    <div key={label}>
                      <div className="text-[22px] font-black text-stat">{n(v as number)}</div>
                      <div className="text-xs text-ink-mute">{label}</div>
                    </div>
                  ))}
                </div>
              ) : (
                <div className="shim h-[58px] rounded-xl" />
              )}
            </section>

            <section className={cn(glass, 'p-5')}>
              {home?.notice ? (
                <Link to={`/posts/${home.notice.id}`} state={{ from }} className="block">
                  <span className="rounded-[9px] bg-[#ffeef0] px-[9px] py-1 text-xs font-extrabold text-[#d22030]">공지</span>
                  <p className="mb-0.5 mt-2.5 text-[15px] font-bold leading-[1.5]">{home.notice.title}</p>
                  <span className="text-xs text-ink-mute">
                    {home.notice.author} · {formatDate(home.notice.createdAt).short}
                  </span>
                </Link>
              ) : (
                <>
                  <span className="rounded-[9px] bg-[#ffeef0] px-[9px] py-1 text-xs font-extrabold text-[#d22030]">공지</span>
                  <p className="mb-0 mt-2.5 text-sm text-ink-mute">{home ? '아직 공지가 없어요' : '불러오는 중…'}</p>
                </>
              )}
            </section>
          </div>
        </aside>
      </div>
      {toast && (
        <div role="status" className="toast pointer-events-none fixed inset-x-0 bottom-[calc(2.25rem+var(--dock))] z-20 flex justify-center">
          <span className="rounded-[14px] bg-toast/90 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,0.25)]">{toast}</span>
        </div>
      )}
    </div>
  );
}
