import { useEffect, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { ArrowLeft } from 'lucide-react';
import { ApiError, deletePost, getPost, Post } from '@/api';
import { formatDate } from '@/formatDate';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Notice } from '@/components/Notice';

type State = { kind: 'loading' } | { kind: 'ok'; post: Post } | { kind: 'missing' } | { kind: 'error'; message: string };

export default function PostDetailPage() {
  const { id } = useParams();
  const navigate = useNavigate();
  const [state, setState] = useState<State>({ kind: 'loading' });
  const [error, setError] = useState('');

  useEffect(() => {
    let alive = true;
    setState({ kind: 'loading' });
    const n = Number(id);
    if (!Number.isInteger(n) || n <= 0) {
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
      navigate('/');
    } catch (e) {
      setError((e as Error).message);
    }
  };

  return (
    <>
      <Button asChild variant="ghost" size="sm" className="mb-3 -ml-2">
        <Link to="/">
          <ArrowLeft size={16} />
          목록
        </Link>
      </Button>
      <Card className="p-5 xs:p-7">
        <h1 className="break-words text-2xl font-black tracking-tight">{post.title}</h1>
        <p className="mt-2 break-words text-sm text-ink-mute" title={formatDate(post.createdAt).full}>
          {post.author} · {formatDate(post.createdAt).short}
        </p>
        <hr className="my-5 border-line" />
        <p className="whitespace-pre-wrap break-words leading-7">{post.content}</p>
        <div className="mt-6 flex items-center justify-between gap-3">
          <span className="text-danger">{error}</span>
          <Button variant="danger" size="sm" onClick={remove}>
            삭제
          </Button>
        </div>
      </Card>
    </>
  );
}
