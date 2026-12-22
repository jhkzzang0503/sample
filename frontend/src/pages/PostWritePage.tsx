import { FormEvent, useEffect, useRef, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { ApiError, createPost } from '@/api';
import { clearDraft, peekDraft, saveDraft } from '@/lib/draft';
import { useAuth } from '@/lib/auth';
import { TITLE_MAX, contentLeft, countChars, cutChars, cutContent } from '@/lib/text';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Input, Textarea } from '@/components/ui/input';
import { PageTitle } from '@/components/PageTitle';

const Counter = ({ left }: { left: number }) => <span className="self-end text-xs text-ink-mute">{left}자 남음</span>;

export default function PostWritePage() {
  const navigate = useNavigate();
  const { member } = useAuth();
  // 세션이 끝나 401 이 났던 글이 있으면(같은 회원일 때만) 되살린다 — 메모리에만 있는 것
  const [restored] = useState(() => (member ? peekDraft(member.loginId) : null));
  const [form, setForm] = useState({ title: restored?.title ?? '', content: restored?.content ?? '' });
  const mounted = useRef(true);
  useEffect(() => {
    clearDraft(); // 한 번 되살렸으면 더는 들고 있지 않는다
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      const post = await createPost(form);
      clearDraft();
      // 응답이 늦어 이미 다른 화면으로 옮겨 갔으면 화면을 끌고 가지 않는다
      if (mounted.current) navigate(`/posts/${post.id}`);
    } catch (err) {
      // 세션이 끝났으면 로그인 화면으로 가게 되니 쓰던 글을 메모리에 맡겨 둔다
      if (err instanceof ApiError && err.status === 401 && member) saveDraft({ loginId: member.loginId, ...form });
      if (mounted.current) {
        setError((err as Error).message);
        setBusy(false);
      }
    }
  };

  return (
    <>
      <PageTitle title="글쓰기" sub={member ? `${member.nickname} 님의 이름으로 올라갑니다` : undefined} />
      {restored && <p role="status" className="mb-3 text-sm font-semibold text-amber-800">로그인이 끝나기 전에 쓰던 글을 되살렸습니다</p>}
      <Card className="max-w-[760px] p-5 xs:p-7">
        <form onSubmit={submit} className="grid gap-4">
          <div className="flex flex-col gap-1">
            <Input aria-label="제목" placeholder="제목" value={form.title} onChange={(e) => setForm({ ...form, title: cutChars(e.target.value, TITLE_MAX) })} />
            <Counter left={TITLE_MAX - countChars(form.title)} />
          </div>
          <div className="flex flex-col gap-1">
            <Textarea aria-label="내용" placeholder="내용" rows={8} value={form.content} onChange={(e) => setForm({ ...form, content: cutContent(e.target.value) })} />
            <Counter left={contentLeft(form.content)} />
          </div>
          {error && <p className="text-danger">{error}</p>}
          <div className="flex justify-end gap-2">
            <Button asChild variant="outline">
              <Link to="/">취소</Link>
            </Button>
            <Button type="submit" disabled={busy}>등록</Button>
          </div>
        </form>
      </Card>
    </>
  );
}
