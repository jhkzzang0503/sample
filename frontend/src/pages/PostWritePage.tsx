import { FormEvent, useEffect, useRef, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { createPost } from '@/api';
import { getLastAuthor, setLastAuthor } from '@/lib/author';
import { AUTHOR_MAX, TITLE_MAX, contentLeft, countChars, cutChars, cutContent } from '@/lib/text';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Input, Textarea } from '@/components/ui/input';
import { PageTitle } from '@/components/PageTitle';

const Counter = ({ left }: { left: number }) => <span className="self-end text-xs text-ink-mute">{left}자 남음</span>;

export default function PostWritePage() {
  const navigate = useNavigate();
  const [form, setForm] = useState({ title: '', content: '', author: getLastAuthor() });
  const mounted = useRef(true);
  useEffect(() => {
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
      setLastAuthor(form.author); // 다음 글에도 이름이 남는다(새로 고치면 지워짐)
      // 응답이 늦어 이미 다른 화면으로 옮겨 갔으면 화면을 끌고 가지 않는다
      if (mounted.current) navigate(`/posts/${post.id}`);
    } catch (err) {
      if (mounted.current) {
        setError((err as Error).message);
        setBusy(false);
      }
    }
  };

  return (
    <>
      <PageTitle title="글쓰기" />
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
          <div className="flex flex-col gap-1">
            <Input aria-label="작성자" placeholder="작성자" value={form.author} onChange={(e) => setForm({ ...form, author: cutChars(e.target.value, AUTHOR_MAX) })} />
            <Counter left={AUTHOR_MAX - countChars(form.author)} />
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
