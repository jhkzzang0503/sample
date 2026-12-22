import { FormEvent, useEffect, useRef, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { Lock } from 'lucide-react';
import { ApiError, Board, createPost, listBoards } from '@/api';
import { clearDraft, peekDraft, saveDraft } from '@/lib/draft';
import { parseCount } from '@/lib/author';
import { useAuth } from '@/lib/auth';
import { TITLE_MAX, contentLeft, countChars, cutChars, cutContent } from '@/lib/text';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Input, Textarea } from '@/components/ui/input';
import { PageTitle } from '@/components/PageTitle';

const Counter = ({ left }: { left: number }) => <span className="self-end text-xs text-ink-mute">{left}자 남음</span>;

export default function PostWritePage() {
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const { member } = useAuth();
  // 세션이 끝나 401 이 났던 글이 있으면(같은 회원일 때만) 되살린다 — 메모리에만 있는 것
  const [restored] = useState(() => (member ? peekDraft(member.loginId) : null));
  const [form, setForm] = useState({ title: restored?.title ?? '', content: restored?.content ?? '' });
  // 고른 게시판 — 되살린 글의 것 > 주소(?board=) > 처음 쓸 수 있는 게시판. null 이면 아직 정하지 않음
  const [picked, setPicked] = useState<number | null>(restored?.boardId ?? parseCount(params.get('board')));
  const [boards, setBoards] = useState<Board[] | null>(null);
  const [boardError, setBoardError] = useState('');
  const [tick, setTick] = useState(0);
  const mounted = useRef(true);
  // 게시판 불러오기가 401 로 끝났을 때 그 순간의 쓰던 글을 맡기려고 최신 값을 들고 있는다
  const latest = useRef({ form, picked });
  latest.current = { form, picked };
  useEffect(() => {
    clearDraft(); // 한 번 되살렸으면 더는 들고 있지 않는다
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  useEffect(() => {
    let alive = true;
    setBoardError('');
    listBoards()
      .then((r) => alive && setBoards(r))
      .catch((e: Error) => {
        // 세션이 끝났으면 로그인 화면으로 가니 쓰던 글을 맡겨 둔다 — 게시판을 아직 못 골랐어도(boardId 없음) 되살아난다
        const { form: f, picked: p } = latest.current;
        // 아무것도 안 썼으면 맡기지 않는다 — 안 그러면 「쓰던 글을 되살렸습니다」가 빈 글로 나온다
        if (e instanceof ApiError && e.status === 401 && member && (f.title.trim() !== '' || f.content.trim() !== '')) saveDraft({ loginId: member.loginId, boardId: p, ...f });
        if (alive) setBoardError(e.message);
      });
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tick]);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  // 쓸 수 있는 게시판 중에서만 고른 것으로 친다 — 그렇지 않으면 첫 번째
  const writable = boards?.filter((b) => b.writable) ?? [];
  const boardId = writable.find((b) => b.id === picked)?.id ?? writable[0]?.id ?? null;

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (boardId === null) return;
    setError('');
    setBusy(true);
    try {
      const post = await createPost({ ...form, boardId });
      clearDraft();
      // 응답이 늦어 이미 다른 화면으로 옮겨 갔으면 화면을 끌고 가지 않는다
      if (mounted.current) navigate(`/posts/${post.id}`);
    } catch (err) {
      // 세션이 끝났으면 로그인 화면으로 가게 되니 쓰던 글을 메모리에 맡겨 둔다
      if (err instanceof ApiError && err.status === 401 && member) saveDraft({ loginId: member.loginId, boardId, ...form });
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
          <div className="flex flex-col gap-2">
            <span className="text-sm font-bold" id="board-label">어디에 쓸까요?</span>
            {boardError ? (
              <div className="flex flex-wrap items-center gap-3 text-danger">
                <span className="min-w-0 break-words">{boardError}</span>
                <Button type="button" variant="outline" size="sm" onClick={() => setTick((t) => t + 1)}>
                  다시 시도
                </Button>
              </div>
            ) : (
              <div role="group" aria-labelledby="board-label" className="flex flex-wrap gap-2">
                {boards === null && <span className="text-sm text-ink-mute">게시판을 불러오는 중…</span>}
                {boards?.map((b) =>
                  b.writable ? (
                    <button
                      key={b.id}
                      type="button"
                      aria-pressed={b.id === boardId}
                      onClick={() => setPicked(b.id)}
                      className={cn(
                        'inline-flex h-11 items-center rounded-full border-[1.5px] px-[18px] text-[15px] font-bold',
                        b.id === boardId ? 'border-accent bg-accent-soft text-accent' : 'border-line bg-white text-ink hover:bg-white/70',
                      )}
                    >
                      {b.name}
                    </button>
                  ) : (
                    <button
                      key={b.id}
                      type="button"
                      disabled
                      title="관리자만 쓸 수 있습니다"
                      className="inline-flex h-11 cursor-not-allowed items-center gap-2 rounded-full border-[1.5px] border-line bg-ink/5 px-[18px] text-[15px] font-bold text-ink-mute"
                    >
                      <Lock size={15} aria-hidden="true" />
                      {b.name} · 관리자만
                    </button>
                  ),
                )}
              </div>
            )}
          </div>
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
            <Button type="submit" disabled={busy || boardId === null}>등록</Button>
          </div>
        </form>
      </Card>
    </>
  );
}
