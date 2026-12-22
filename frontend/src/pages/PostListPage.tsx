import { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom';
import { ChevronRight, PenLine } from 'lucide-react';
import { ApiError, Board, listBoards, listPosts, Post } from '@/api';
import { formatDate } from '@/formatDate';
import { parseCount } from '@/lib/author';
import { pageItems } from '@/lib/text';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Hero } from '@/components/Hero';
import { BoardTabs } from '@/components/BoardTabs';
import { Notice } from '@/components/Notice';

type Data = { board: number | null; page: number; posts: Post[]; totalPages: number; totalElements: number };
// 쪽 번호가 너무 크면 서버 · 계산이 못 다루니 여기서 자른다 — 넘으면 마지막 쪽으로 돌아가게 된다.
const PAGE_CAP = 1_000_000;

/** 목록 — 쪽 번호는 주소(?page=2, 1부터)에 둬서 뒤로 가기 · 새로 고침에도 그 쪽이 유지된다. */
export default function PostListPage() {
  const [params] = useSearchParams();
  const location = useLocation();
  const navigate = useNavigate();
  const page = Math.max(0, (parseCount(params.get('page'), PAGE_CAP) ?? 1) - 1);
  // 게시판은 주소(?board=)에 둔다 — 새로 고침 · 뒤로 가기에서 유지된다. 없으면 전체.
  const boardParam = params.get('board');
  const board = parseCount(boardParam);
  const [boards, setBoards] = useState<Board[] | null>(null);
  const [data, setData] = useState<Data | null>(null);
  const [error, setError] = useState(''); // 글 목록 오류
  const [boardsError, setBoardsError] = useState(''); // 게시판 목록 오류 — 글 목록 오류와 따로 둔다
  const [tick, setTick] = useState(0); // 글 목록 「다시 시도」
  const [boardsTick, setBoardsTick] = useState(0); // 게시판 「다시 시도」
  const [missing, setMissing] = useState(false); // 없는 · 숨긴 게시판

  const go = (p: number, replace = false) => {
    const q = new URLSearchParams();
    if (board !== null) q.set('board', String(board));
    if (p > 0) q.set('page', String(p + 1));
    const s = q.toString();
    navigate(s ? `/?${s}` : '/', { replace });
  };

  useEffect(() => {
    let alive = true;
    setBoardsError('');
    listBoards()
      .then((r) => alive && setBoards(r))
      .catch((e) => alive && setBoardsError(e.message));
    return () => {
      alive = false;
    };
  }, [boardsTick]);

  useEffect(() => {
    let alive = true;
    setError('');
    if (boardParam !== null && board === null) {
      setData(null);
      setMissing(true);
      return;
    }
    setMissing(false);
    listPosts(page, undefined, board ?? undefined)
      .then((r) => {
        if (!alive) return;
        // 마지막 쪽을 넘으면(글을 지워 쪽이 줄었을 때) 마지막 쪽으로 돌아간다
        if (r.content.length === 0 && r.totalPages > 0 && page >= r.totalPages) return go(r.totalPages - 1, true);
        setData({ board, page, posts: r.content, totalPages: r.totalPages, totalElements: r.totalElements });
      })
      .catch((e) => {
        if (!alive) return;
        // 불러오지 못하면 다른 쪽 글을 이 쪽인 것처럼 보이지 않는다
        setData(null);
        if (e instanceof ApiError && e.status === 404) setMissing(true);
        else setError(e.message);
      });
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [page, board, boardParam, tick]);

  // 쪽을 넘기는 동안은 앞 쪽의 목록을 흐리게 두어 빈 화면이 번쩍이지 않게 한다 (오류가 나면 data 가 비워져 보이지 않는다)
  // 다른 게시판의 자료는 새 게시판 것처럼 보이지 않게 아예 가린다 — 같은 게시판에서 쪽만 넘길 때만 흐리게 둔다
  const shown = data !== null && data.board === board ? data : null;
  const loading = shown !== null && shown.page !== page;
  const from = location.pathname + location.search;

  return (
    <>
      <Hero title="오늘은 어떤 이야기가 있을까요?" sub="이야기를 나누고 글을 남겨 보세요." />

      {boards && <BoardTabs boards={boards} current={missing ? -1 : board} />}

      {missing && <Notice title="게시판이 없습니다" detail="없는 게시판이거나 주소가 잘못되었습니다." />}

      {!missing && (
        <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
          <p className="text-sm text-ink-mute">{shown ? `${board === null ? '전체' : (boards?.find((b) => b.id === board)?.name ?? '')} ${shown.totalElements}건` : ''}</p>
          {/* 게시판에서 글쓰기를 누르면 그 게시판이 골라져 있다 */}
          <Button asChild>
            <Link to={board !== null ? `/write?board=${board}` : '/write'}>
              <PenLine size={16} />
              글쓰기
            </Link>
          </Button>
        </div>
      )}

      {boardsError && (
        <div className="mb-3 flex flex-wrap items-center gap-3 rounded-xl bg-red-50 px-4 py-3 text-danger">
          <span className="min-w-0 flex-1 break-words">{boardsError}</span>
          <Button variant="outline" size="sm" onClick={() => setBoardsTick((t) => t + 1)}>
            다시 시도
          </Button>
        </div>
      )}
      {error && (
        <div className="mb-3 flex flex-wrap items-center gap-3 rounded-xl bg-red-50 px-4 py-3 text-danger">
          <span className="min-w-0 flex-1 break-words">{error}</span>
          <Button variant="outline" size="sm" onClick={() => setTick((t) => t + 1)}>
            다시 시도
          </Button>
        </div>
      )}
      {shown && shown.posts.length === 0 && !loading && <p className="py-10 text-center text-ink-mute">아직 글이 없습니다</p>}

      {shown && shown.posts.length > 0 && (
        <Card aria-busy={loading} className={cn('overflow-hidden transition-opacity', loading && 'opacity-60')}>
          <ul>
            {shown.posts.map((p) => (
              <li key={p.id} className="border-b border-line last:border-b-0">
                <Link
                  to={`/posts/${p.id}`}
                  state={{ from }}
                  className="flex items-center gap-3 px-4 py-4 hover:bg-accent-soft/60 xs:px-5"
                >
                  <span className="min-w-0 flex-1">
                    <span className="block break-words font-bold">{p.title}</span>
                    <span className="mt-1.5 flex min-w-0 items-center gap-2 text-sm text-ink-mute" title={formatDate(p.createdAt).full}>
                      <Avatar name={p.author} />
                      <span className="min-w-0 break-words">
                        {board === null && <span className="mr-1.5 rounded-md bg-ink/5 px-1.5 py-0.5 text-xs font-bold text-ink-sub">{p.boardName}</span>}
                        {p.author} · {formatDate(p.createdAt).short}
                      </span>
                    </span>
                  </span>
                  <ChevronRight size={18} className="shrink-0 text-ink-mute" aria-hidden="true" />
                </Link>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {shown && shown.totalPages > 0 && (
        <nav aria-label="쪽" className="mt-5 flex flex-wrap items-center justify-center gap-1">
          <Button variant="outline" size="sm" disabled={page === 0} onClick={() => go(page - 1)}>
            이전
          </Button>
          {pageItems(page, shown.totalPages).map((it, i) =>
            it === '…' ? (
              <span key={`gap${i}`} className="px-1 text-ink-mute">…</span>
            ) : (
              <Button
                key={it}
                size="sm"
                variant={it === page ? 'default' : 'outline'}
                className={cn(it === page && 'pointer-events-none')}
                aria-current={it === page ? 'page' : undefined}
                onClick={() => go(it)}
              >
                {it + 1}
              </Button>
            ),
          )}
          <Button variant="outline" size="sm" disabled={page >= shown.totalPages - 1} onClick={() => go(page + 1)}>
            다음
          </Button>
        </nav>
      )}
    </>
  );
}
