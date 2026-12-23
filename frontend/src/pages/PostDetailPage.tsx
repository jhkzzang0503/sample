import { useEffect, useRef, useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { ArrowLeft } from 'lucide-react';
import { ApiError, deletePost, getPost, Post } from '@/api';
import { formatDate } from '@/formatDate';
import { parseCount } from '@/lib/author';
import { Avatar } from '@/components/Avatar';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Notice } from '@/components/Notice';

type State = { kind: 'loading' } | { kind: 'ok'; post: Post } | { kind: 'missing' } | { kind: 'error'; message: string };

export default function PostDetailPage() {
  const { id } = useParams();
  const navigate = useNavigate();
  const location = useLocation();
  // 목록에서 열었으면 보던 쪽으로 · 주소로 바로 열었으면 1쪽
  const back = (location.state as { from?: string } | null)?.from ?? '/';
  const [state, setState] = useState<State>({ kind: 'loading' });
  const [error, setError] = useState('');
  const mounted = useRef(true);
  const currentId = useRef(id);
  currentId.current = id;
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  useEffect(() => {
    let alive = true;
    setState({ kind: 'loading' });
    setError('');
    const n = parseCount(id);
    if (n === null || n <= 0) {
      setState({ kind: 'missing' });
      return;
    }
    getPost(n)
      .then((post) => alive && setState({ kind: 'ok', post }))
      .catch((e: Error) => {
        if (!alive) return;
        setState(e instanceof ApiError && e.status === 404 ? { kind: 'missing' } : { kind: 'error', message: e.message });
      });
    return () => {
      alive = false;
    };
  }, [id]);

  if (state.kind === 'loading') return <p className="py-10 text-center text-ink-mute">불러오는 중…</p>;
  if (state.kind === 'missing') return <Notice title="글이 없습니다" detail="지워졌거나 주소가 잘못되었습니다." />;
  if (state.kind === 'error') return <Notice title="글을 불러오지 못했습니다" detail={state.message} />;

  const { post } = state;
  const remove = async () => {
    setError('');
    try {
      await deletePost(post.id);
      // 응답이 늦어 이미 다른 화면으로 옮겨 갔으면 화면을 끌고 가지 않는다
      if (mounted.current && currentId.current === id) navigate(back);
    } catch (e) {
      if (mounted.current && currentId.current === id) setError((e as Error).message);
    }
  };

  return (
    <>
      <Button asChild variant="ghost" size="sm" className="mb-3 -ml-2">
        <Link to={back}>
          <ArrowLeft size={16} />
          목록
        </Link>
      </Button>
      <Card className="p-5 xs:p-7">
        <p className="mb-2 text-[13px] font-extrabold text-accent">{post.boardName}</p>
        <h1 className="break-words text-2xl font-black tracking-tight">{post.title}</h1>
        <p className="mt-3 flex min-w-0 items-center gap-2 text-sm text-ink-mute" title={formatDate(post.createdAt).full}>
          <Avatar name={post.author} className="size-7" />
          <span className="min-w-0 break-words">
            {post.author} · {formatDate(post.createdAt).short}
          </span>
        </p>
        <hr className="my-5 border-line" />
        <p className="whitespace-pre-wrap break-words leading-7">{post.content}</p>
        <div className="mt-6 flex items-center justify-between gap-3">
          <span className="min-w-0 break-words text-danger">{error}</span>
          <Button variant="danger" size="sm" onClick={remove}>
            삭제
          </Button>
        </div>
      </Card>
    </>
  );
}
