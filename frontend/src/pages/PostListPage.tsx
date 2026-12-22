import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { ChevronRight, PenLine } from 'lucide-react';
import { listPosts, Post } from '@/api';
import { formatDate } from '@/formatDate';
import { pageItems } from '@/lib/text';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { PageTitle } from '@/components/PageTitle';

/** 목록 — 쪽 번호는 주소(?page=2, 1부터)에 둬서 뒤로 가기 · 새로 고침에도 그 쪽이 유지된다. */
export default function PostListPage() {
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const page = Math.max(0, (parseInt(params.get('page') ?? '1', 10) || 1) - 1);
  const [posts, setPosts] = useState<Post[]>([]);
  const [totalPages, setTotalPages] = useState(0);
  const [totalElements, setTotalElements] = useState(0);
  const [loaded, setLoaded] = useState(false);
  const [error, setError] = useState('');

  const go = (p: number, replace = false) => navigate(p === 0 ? '/' : `/?page=${p + 1}`, { replace });

  useEffect(() => {
    let alive = true;
    setError('');
    listPosts(page)
      .then((r) => {
        if (!alive) return;
        // 마지막 쪽을 넘으면(글을 지워 쪽이 줄었을 때) 마지막 쪽으로 돌아간다
        if (r.content.length === 0 && r.totalPages > 0 && page >= r.totalPages) return go(r.totalPages - 1, true);
        setPosts(r.content);
        setTotalPages(r.totalPages);
        setTotalElements(r.totalElements);
        setLoaded(true);
      })
      .catch((e) => alive && setError(e.message));
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [page]);

  return (
    <>
      <PageTitle
        title="게시판"
        sub={loaded ? `전체 ${totalElements}건` : undefined}
        action={
          <Button asChild>
            <Link to="/write">
              <PenLine size={16} />
              글쓰기
            </Link>
          </Button>
        }
      />

      {error && <p className="mb-3 text-danger">{error}</p>}
      {loaded && posts.length === 0 && <p className="py-10 text-center text-ink-mute">아직 글이 없습니다</p>}

      {posts.length > 0 && (
        <Card className="overflow-hidden">
          <ul>
            {posts.map((p) => (
              <li key={p.id} className="border-b border-line last:border-b-0">
                <Link to={`/posts/${p.id}`} className="flex items-center gap-3 px-4 py-4 hover:bg-accent-soft/60 xs:px-5">
                  <span className="min-w-0 flex-1">
                    <span className="block break-words font-bold">{p.title}</span>
                    <span className="mt-1 block break-words text-sm text-ink-mute" title={formatDate(p.createdAt).full}>
                      {p.author} · {formatDate(p.createdAt).short}
                    </span>
                  </span>
                  <ChevronRight size={18} className="shrink-0 text-ink-mute" aria-hidden="true" />
                </Link>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {totalPages > 0 && (
        <nav aria-label="쪽" className="mt-5 flex flex-wrap items-center justify-center gap-1">
          <Button variant="outline" size="sm" disabled={page === 0} onClick={() => go(page - 1)}>
            이전
          </Button>
          {pageItems(page, totalPages).map((it, i) =>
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
          <Button variant="outline" size="sm" disabled={page >= totalPages - 1} onClick={() => go(page + 1)}>
            다음
          </Button>
        </nav>
      )}
    </>
  );
}
