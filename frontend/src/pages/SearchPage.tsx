import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Link, useLocation, useNavigate, useNavigationType, useSearchParams } from 'react-router-dom';
import { Search } from 'lucide-react';
import { ApiError, Board, listBoards, PostPage, searchPosts } from '@/api';
import type { Post } from '@/api';
import { formatAgo } from '@/formatDate';
import { parseCount } from '@/lib/author';
import { boardTone } from '@/lib/board';
import { clampQuery, excerpt, FIELDS, highlight, parseField, SEARCH_MAX, tooLong } from '@/lib/search';
import { pageItems } from '@/lib/text';
import { cn } from '@/lib/utils';
import { useScrollMemory } from '@/lib/scroll';
import { Button } from '@/components/ui/button';

// 쪽 번호가 너무 크면 서버 · 계산이 못 다루니 여기서 자른다 (글 목록과 같다)
const PAGE_CAP = 1_000_000;
const WAIT_MS = 300; // 입력이 멈춘 뒤 이 시간이 지나면 찾는다
const pg = 'inline-flex h-11 min-w-11 items-center justify-center rounded-xl px-2';

type Result = { base: string; page: number; posts: Post[]; totalPages: number; totalElements: number };

/** 시안의 알약 묶음 — 고른 것은 흰 바탕 · 굵은 글 */
function Seg({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div role="group" aria-label={label} className="inline-flex max-w-full flex-wrap gap-0.5 rounded-[14px] bg-ink/5 p-1">
      {children}
    </div>
  );
}
function SegButton({ on, onClick, children }: { on: boolean; onClick: () => void; children: ReactNode }) {
  return (
    <button
      type="button"
      aria-pressed={on}
      onClick={onClick}
      className={cn('h-11 rounded-[11px] px-4 text-sm', on ? 'bg-raised font-extrabold text-ink shadow-[0_2px_8px_rgba(0,0,0,0.08)]' : 'text-ink-sub')}
    >
      {children}
    </button>
  );
}

/** 찾은 말에 노란 바탕 — 글자를 그대로 나눠 그린다(HTML 로 넣지 않음). on 이 아니면 그대로. */
function Marked({ text, q, on }: { text: string; q: string; on: boolean }) {
  if (!on) return <>{text}</>;
  return (
    <>
      {highlight(text, q).map((p, i) =>
        p.hit ? (
          <mark key={i} className="rounded bg-mark text-inherit">
            {p.s}
          </mark>
        ) : (
          <span key={i}>{p.s}</span>
        ),
      )}
    </>
  );
}

/** 검색 화면 (#1124) — 조건은 모두 주소(?q= &board= &field= &page=)에 둔다: 새로 고침 · 뒤로 가기에서 같은 결과가 나온다. */
export default function SearchPage() {
  const [params, setParams] = useSearchParams();
  const navigate = useNavigate();
  const location = useLocation();
  const qParam = params.get('q') ?? '';
  const q = qParam.trim();
  const long = tooLong(qParam);
  const boardRaw = params.get('board');
  const board = parseCount(boardRaw);
  const badBoard = boardRaw !== null && board === null;
  const field = parseField(params.get('field'));
  const page = Math.max(0, (parseCount(params.get('page'), PAGE_CAP) ?? 1) - 1);

  const [boards, setBoards] = useState<Board[] | null>(null);
  const [boardsError, setBoardsError] = useState(false);
  const [boardsTick, setBoardsTick] = useState(0);
  const [data, setData] = useState<Result | null>(null);
  const [error, setError] = useState('');
  const [missing, setMissing] = useState(false); // 없는 · 숨긴 게시판
  const [tick, setTick] = useState(0);

  // 입력 칸 — 주소는 멈춘 뒤에 바꾼다(한글을 만드는 중에도 멈추면 그때의 글로 찾는다). 찾는 동안 입력 칸의 글 · 커서는 건드리지 않는다.
  // pushed: 이 화면이 마지막으로 주소에 쓴 q (그와 다른 q 가 오면 링크 · 뒤로 가기로 바뀐 것)
  // locked: 지금 기록이 Enter · 고르기 · 쪽 이동으로 남긴 것이면 true — 다음 자동 반영은 새 기록으로 쌓고, 그 뒤는 바꿔 쓴다
  const [text, setText] = useState(() => clampQuery(qParam));
  const textRef = useRef(text); // 입력 칸의 지금 글 — 타이머 · 고르기가 읽는다
  const pushed = useRef(qParam.trim());
  const locked = useRef(qParam.trim() !== '');
  const timer = useRef<number | undefined>(undefined);
  const composing = useRef(false);
  const paramsRef = useRef(params); // 지금 주소 — 타이머가 도는 순간의 주소를 읽게 한다(렌더 때의 옛 값이 아니라)
  paramsRef.current = params;
  const navType = useNavigationType();
  const setTyped = (v: string) => {
    textRef.current = v;
    setText(v);
  };

  const urlFor = (next: { q?: string; board?: number | null; field?: string; page?: number }) => {
    const cur = paramsRef.current;
    const p = new URLSearchParams();
    const nq = next.q ?? cur.get('q') ?? '';
    const nb = next.board === undefined ? parseCount(cur.get('board')) : next.board;
    const nf = next.field ?? parseField(cur.get('field'));
    if (nq) p.set('q', nq);
    if (nb !== null) p.set('board', String(nb));
    if (nf !== 'all') p.set('field', nf);
    if (next.page) p.set('page', String(next.page + 1));
    return p;
  };
  /** auto — 멈춘 뒤의 자동 반영. Enter(auto 아님)는 기록을 남기고, 주소가 이미 같으면 같은 주소를 또 쌓지 않는다. */
  const commit = (value: string, auto: boolean) => {
    window.clearTimeout(timer.current);
    const v = clampQuery(value).trim();
    if (v === (paramsRef.current.get('q') ?? '').trim()) {
      if (!auto) locked.current = true;
      return;
    }
    // 말이 바뀔 때 지금 기록이 자동 반영으로 생긴 임시 기록이면 바꿔 쓴다(치다 만 말이 기록에 남지 않게) — Enter 도 같다
    const replace = !locked.current;
    locked.current = !auto;
    pushed.current = v;
    setParams(urlFor({ q: v, page: 0 }), { replace });
  };
  const schedule = () => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => commit(textRef.current, true), WAIT_MS);
  };
  // 게시판 · 찾을 곳 · 쪽 고르기 — 기다리던 타이머는 끄고, 입력 칸의 말이 주소와 다르면 함께 싣는다(말이 바뀌었으면 첫 쪽)
  const go = (next: Parameters<typeof urlFor>[0], replace = false) => {
    window.clearTimeout(timer.current);
    const v = clampQuery(textRef.current).trim();
    const changed = next.q === undefined && v !== (paramsRef.current.get('q') ?? '').trim();
    const to = changed ? { ...next, q: v, page: 0 } : next;
    const p = urlFor(to);
    pushed.current = (p.get('q') ?? '').trim();
    // 말이 바뀐 채 고르면 임시 기록은 바꿔 쓰고, 이미 반영된 말에서 고르는 것은 쌓는다
    const temp = changed && !locked.current;
    locked.current = pushed.current !== '';
    navigate(`/search?${p.toString()}`, { replace: replace || temp });
  };
  // 화면을 떠나면 기다리던 것을 버린다
  useEffect(() => () => window.clearTimeout(timer.current), []);
  // 뒤로 가기(q 가 같아도) · 링크로 q 가 바뀌었으면 타이머를 끄고 입력 칸도 주소에 맞춘다. 우리가 쓴 주소 변경에는 건드리지 않는다.
  useEffect(() => {
    if (navType !== 'POP' && qParam.trim() === pushed.current) return;
    window.clearTimeout(timer.current);
    pushed.current = qParam.trim();
    locked.current = qParam.trim() !== '';
    setTyped(clampQuery(qParam));
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 주소(location.key)가 바뀔 때만 입력칸을 주소에 맞춘다 — 안에서 읽는 값이 바뀌었다고 다시 맞추면 입력 중인 글자가 지워진다
  }, [location.key]);

  useEffect(() => {
    let alive = true;
    setBoardsError(false);
    listBoards()
      .then((r) => alive && setBoards(r))
      .catch(() => alive && setBoardsError(true)); // 게시판 목록이 없어도 전체 검색은 된다
    return () => {
      alive = false;
    };
  }, [boardsTick]);

  const base = `${q}\n${board}\n${field}`;
  const searchable = q !== '' && !long && !badBoard;
  useEffect(() => {
    setError('');
    setMissing(false);
    if (!searchable) {
      setData(null);
      return;
    }
    let alive = true; // 조건이 바뀌거나 화면을 떠나면 늦게 온 응답은 버린다
    const ac = new AbortController();
    searchPosts({ q, field, board: board ?? undefined, page }, ac.signal)
      .then((r: PostPage) => {
        if (!alive) return;
        // 마지막 쪽을 넘었으면 마지막 쪽으로
        if (r.content.length === 0 && r.totalPages > 0 && page >= r.totalPages) {
          setParams(urlFor({ page: r.totalPages - 1 }), { replace: true });
          return;
        }
        setData({ base, page, posts: r.content, totalPages: r.totalPages, totalElements: r.totalElements });
      })
      .catch((e) => {
        if (!alive) return;
        setData(null);
        if (e instanceof ApiError && e.status === 404) setMissing(true);
        else setError(e.message);
      });
    return () => {
      alive = false;
      ac.abort();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 검색 조건 · 다시 시도가 바뀔 때만 요청한다 — 안에서 읽는 다른 값 때문에 되풀이하면 요청이 늘어난다
  }, [q, field, board, page, searchable, tick]);

  // 다른 조건의 결과는 이 조건의 것처럼 보이지 않게 가린다 — 같은 조건에서 쪽만 넘길 때만 앞 쪽을 흐리게 둔다
  const shown = searchable && data !== null && data.base === base ? data : null;
  const loading = searchable && !error && !missing && (shown === null || shown.page !== page);
  const from = location.pathname + location.search;
  useScrollMemory(shown !== null && !loading); // 글을 보고 뒤로 오면 보던 자리에서 이어진다 (#1243)
  const inTitle = field === 'all' || field === 'title';
  const inContent = field === 'all' || field === 'content';
  const inAuthor = field === 'all' || field === 'author';

  let empty: { title: string; sub: string; action?: ReactNode } | null = null;
  if (long) empty = { title: `검색어는 ${SEARCH_MAX}자까지예요`, sub: '낱말을 줄여서 다시 찾아 주세요' };
  else if (q === '') empty = { title: '무엇을 찾을까요?', sub: '검색어를 한 글자 이상 적어 주세요' };
  else if (badBoard || missing)
    empty = {
      title: '없는 게시판이에요',
      sub: '전체 게시판에서 찾아보세요',
      action: (
        <Button variant="outline" onClick={() => go({ board: null, page: 0 })}>
          전체 게시판에서 찾기
        </Button>
      ),
    };
  else if (shown && shown.totalElements === 0 && !loading) empty = { title: `「${q}」에 맞는 글이 없어요`, sub: '낱말을 줄이거나 전체 게시판에서 찾아보세요' };

  return (
    <div className="flex flex-col gap-[18px]">
      <h1 className="text-[28px] font-black tracking-[-0.03em]">검색</h1>
      <form
        role="search"
        onSubmit={(e) => {
          e.preventDefault();
          commit(textRef.current, false);
        }}
        className="flex h-[62px] items-center gap-3.5 rounded-[20px] border-2 border-accent bg-surface px-[22px] shadow-[0_0_0_5px_rgba(91,91,247,0.12)]"
      >
        <Search size={24} strokeWidth={2.2} aria-hidden="true" className="shrink-0 text-ink-sub" />
        <input
          type="search"
          aria-label="검색어"
          value={text}
          autoFocus
          autoComplete="off"
          placeholder="찾고 싶은 말을 적어 주세요"
          onChange={(e) => {
            // 한글을 만드는 중에는 글을 자르지 않는다 — 끝난 뒤에 자른다. 찾는 것은 멈춘 뒤 그때의 글로.
            setTyped(composing.current ? e.target.value : clampQuery(e.target.value));
            schedule();
          }}
          onCompositionStart={() => {
            composing.current = true;
          }}
          onCompositionEnd={(e) => {
            composing.current = false;
            setTyped(clampQuery(e.currentTarget.value));
            schedule();
          }}
          className="w-full min-w-0 border-0 bg-transparent text-[19px] font-bold outline-none"
        />
      </form>

      <div className="flex flex-wrap gap-2.5">
        <Seg label="게시판">
          <SegButton on={board === null && !badBoard} onClick={() => go({ board: null, page: 0 })}>
            전체 게시판
          </SegButton>
          {boards?.map((b) => (
            <SegButton key={b.id} on={board === b.id} onClick={() => go({ board: b.id, page: 0 })}>
              {b.name}
            </SegButton>
          ))}
        </Seg>
        <Seg label="찾을 곳">
          {FIELDS.map((f) => (
            <SegButton key={f.value} on={field === f.value} onClick={() => go({ field: f.value, page: 0 })}>
              {f.label}
            </SegButton>
          ))}
        </Seg>
      </div>
      {boardsError && (
        <p className="text-sm text-ink-mute">
          게시판 목록을 받지 못했어요. 전체 게시판에서는 찾을 수 있어요.{' '}
          <button type="button" className="font-bold text-accent-strong underline" onClick={() => setBoardsTick((t) => t + 1)}>
            다시 받기
          </button>
        </p>
      )}

      {error && (
        <div role="alert" className="flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
          <span className="min-w-0 flex-1 break-words">{error}</span>
          <Button variant="outline" size="sm" onClick={() => setTick((t) => t + 1)}>
            다시 시도
          </Button>
        </div>
      )}

      {loading && shown === null && !error && (
        <p role="status" className="px-1 text-[15px] text-ink-sub">
          찾는 중이에요…
        </p>
      )}

      {shown && shown.totalElements > 0 && (
        <>
          <p role="status" className="mx-1 text-[15px] text-ink-sub">
            「{q}」 검색 결과 <b className="text-ink">{shown.totalElements.toLocaleString('ko-KR')}건</b>
          </p>
          <section aria-busy={loading} className={cn('glass-card flex flex-col px-3.5 py-2 transition-opacity', loading && 'opacity-60')}>
            {shown.posts.map((p) => (
              <Link
                key={p.id}
                to={`/posts/${p.id}`}
                state={{ from }}
                className="alert-row flex flex-col gap-[7px] rounded-[14px] border-b border-ink/[0.07] px-3.5 py-[18px] last:border-b-0"
              >
                <span className="flex items-baseline gap-2">
                  <span className="shrink-0 rounded-lg px-2 py-[3px] text-xs font-extrabold" style={boardTone(p.boardName)}>
                    {p.boardName}
                  </span>
                  <b className="min-w-0 break-words text-[17px] leading-[1.4]">
                    <Marked text={p.title} q={q} on={inTitle} />
                  </b>
                </span>
                <span className="break-words text-[15px] leading-[1.6] text-ink-sub">
                  <Marked text={excerpt(p.content, inContent ? q : '')} q={q} on={inContent} />
                </span>
                <span className="text-[13px] text-ink-soft">
                  <Marked text={p.author} q={q} on={inAuthor} /> · {formatAgo(p.createdAt)} · 공감 {p.likeCount} · 댓글 {p.commentCount}
                </span>
              </Link>
            ))}
          </section>
          <p className="text-center text-[13px] text-ink-soft">결과가 많으면 열 건씩 쪽으로 나눠 보여요</p>
        </>
      )}

      {empty && (
        <section className="glass-card flex flex-col items-center gap-3 px-6 py-[72px] text-center">
          <Search size={60} strokeWidth={1.8} aria-hidden="true" className="text-[#a9b1bd]" />
          <b role="status" className="text-[19px]">
            {empty.title}
          </b>
          <span className="text-[15px] text-ink-sub">{empty.sub}</span>
          {empty.action}
        </section>
      )}

      {shown && shown.totalPages > 1 && (
        <nav aria-label="쪽" className="flex flex-wrap items-center justify-center gap-1.5 text-sm">
          <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page === 0} onClick={() => go({ page: page - 1 })}>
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
                onClick={() => go({ page: it })}
              >
                {it + 1}
              </button>
            ),
          )}
          <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page >= shown.totalPages - 1} onClick={() => go({ page: page + 1 })}>
            다음
          </button>
        </nav>
      )}
    </div>
  );
}
