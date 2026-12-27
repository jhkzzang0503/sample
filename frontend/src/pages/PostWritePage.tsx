import { FormEvent, useEffect, useRef, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { Link, Navigate, useLocation, useNavigate, useNavigationType, useParams, useSearchParams } from 'react-router-dom';
import { Check, Lock } from 'lucide-react';
import { ApiError, Board, Post, TimeoutError, createPost, currentAuthGen, deletePost, getPost, listBoards, updatePost } from '@/api';
import { isGone, markGone } from '@/lib/gone';
import { setFlash } from '@/lib/flash';
import { forgetPostLists } from '@/lib/query';
import { clearDraft, peekDraft, saveDraft } from '@/lib/draft';
import { parseCount } from '@/lib/author';
import { boardDot, boardTone } from '@/lib/board';
import { safeBack, useAuth } from '@/lib/auth';
import { CONTENT_MAX, TITLE_MAX, clip, contentLeft, countChars, cutChars, cutContent } from '@/lib/text';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { Button } from '@/components/ui/button';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { Notice } from '@/components/Notice';
import { PhotoPicker, usePhotos, type SavedPhoto } from '@/components/PhotoPicker';

type Loaded = { kind: 'loading' } | { kind: 'ok'; post: Post } | { kind: 'missing' } | { kind: 'forbidden' } | { kind: 'error'; message: string };
type Done = { kind: 'posted' | 'edited'; postId: number; boardName: string } | { kind: 'gone' };

const box = 'rounded-2xl border-[1.5px] bg-white transition-colors';
const lineOf = (bad: boolean) => (bad ? 'border-[#f04452]' : 'border-ink/12 focus-within:border-accent');

/**
 * 글쓰기 · 글 고치기 (주소가 /posts/:id/edit 이면 고치기) — 확정 시안의 글쓰기 (#1115).
 * 두 주소가 같은 화면 틀을 쓰므로 주소(새 글 · 어느 글)가 바뀌면 칸을 새로 만든다 — 앞 화면의 글 · 완료 화면 · 늦게 온 응답이 남지 않게.
 * 완료 화면에서 메뉴 「글쓰기」를 다시 누르면 새 글 칸으로 돌아간다(쓰던 중에 다시 누르면 쓰던 글을 그대로 둔다).
 */
export default function PostWritePage() {
  const { id } = useParams();
  const { key } = useLocation();
  const [gen, setGen] = useState(0);
  const finished = useRef(false);
  const mountedOnce = useRef(false);
  useEffect(() => {
    if (!mountedOnce.current) {
      mountedOnce.current = true;
      return;
    }
    if (finished.current) {
      finished.current = false;
      setGen((g) => g + 1);
    }
  }, [key]);
  return (
    <WriteForm
      key={`${id ?? 'new'}-${gen}`}
      onFinished={(v) => {
        finished.current = v;
      }}
    />
  );
}

function WriteForm({ onFinished }: { onFinished: (finished: boolean) => void }) {
  const location = useLocation();
  const navType = useNavigationType();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const { id } = useParams();
  const [params] = useSearchParams();
  const { member } = useAuth();
  // 이 화면을 연 로그인의 번호 — 그 뒤 로그아웃 · 다른 로그인이 있었으면 늦게 끝난 요청이 글을 맡기지 않는다 (#1287)
  const [authGen] = useState(currentAuthGen);
  const editing = id !== undefined;
  const editId = editing ? parseCount(id) : null;
  // 목록에서 열었던 글이면 보던 쪽 · 고친 뒤에도 그 상태를 이어 준다
  // 앱 안 주소만 받는다 (#1243)
  const from = safeBack((location.state as { from?: unknown } | null)?.from);

  // 세션이 끝나 401 이 났던 새 글이 있으면(같은 회원일 때만) 되살린다 — 메모리에만 있는 것
  // 고치던 글이면 같은 글일 때만 — 새 글 · 다른 글의 것은 되살리지 않는다
  const [restored, setRestored] = useState(() => (member ? peekDraft(member.loginId, editing ? (editId ?? -1) : null) : null));
  const [form, setForm] = useState({ title: restored?.title ?? '', content: restored?.content ?? '' });
  // 고른 게시판 — 되살린 글의 것 > 주소(?board=) > 처음 쓸 수 있는 게시판. null 이면 아직 정하지 않음
  const [picked, setPicked] = useState<number | null>(restored?.boardId ?? parseCount(params.get('board')));
  const [boards, setBoards] = useState<Board[] | null>(null);
  const [boardError, setBoardError] = useState('');
  const [tick, setTick] = useState(0);
  const [reload, setReload] = useState(0); // 고칠 글 불러오기 「다시 시도」
  const [loaded, setLoaded] = useState<Loaded>(editing ? { kind: 'loading' } : { kind: 'missing' });
  const [tried, setTried] = useState(false);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [asking, setAsking] = useState(false);
  const [askError, setAskError] = useState('');
  const [done, setDone] = useState<Done | null>(null);
  // 시간 초과로 서버가 받았는지 모르는 글인가 — 다시 맡길 때마다 이어 준다(401 이 나도 「먼저 확인」 안내가 남게) (#1243)
  const unsureRef = useRef(restored?.unsure ?? false);
  // 떠나는 순간의 최신 글 · 사진 — 시간 초과 뒤에 더 고친 것을 다시 맡기려고
  const leaving = useRef<{ boardId: number | null; ok: boolean; done: boolean }>({ boardId: null, ok: false, done: false });
  // 「사진 넣기」 · 「빼기」 에서 세션이 끝났음을 알게 되면 저장할 때와 똑같이 쓰던 글을 맡긴다 (#1118)
  const photos = usePhotos((lostUpload) => {
    const { form: f, picked: p, loadedOk } = latest.current;
    if (!member || (editing && !(loadedOk && editId !== null))) return;
    if (keepDraft(p, f, photos.snapshot(lostUpload), unsureRef.current)) photos.keep();
  });
  /** 쓰던 글을 메모리에 맡긴다. 새 글은 제목 · 내용 · 올라간 사진이 하나도 없으면 맡기지 않는다 (#1287) — 맡겼으면 true */
  function keepDraft(boardOf: number | null, f: { title: string; content: string }, snap: { photos: SavedPhoto[]; lost: boolean }, unsure: boolean): boolean {
    if (!member || currentAuthGen() !== authGen) return false;
    if (!editing && !f.title.trim() && !f.content.trim() && snap.photos.length === 0) {
      clearDraft(null);
      return false;
    }
    saveDraft({ loginId: member.loginId, postId: editing ? editId : null, boardId: boardOf, ...f, photos: snap.photos, photosLost: snap.lost, unsure });
    return true;
  }
  // 되살린 글이면 그때 올려 둔 사진을 번호째 되살린다 (#1118)
  useEffect(() => {
    if (restored?.photos?.length) photos.restore(restored.photos);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 열 때 한 번만 되살린다 — restored · photos 가 바뀌었다고 다시 되살리면 사진이 겹친다
  }, []);
  const photosRef = useRef(photos);
  photosRef.current = photos;
  const mounted = useRef(true);
  const inflight = useRef(false); // 등록 · 저장 · 지우기를 연달아 눌러도 한 번만 보낸다
  // 게시판 불러오기가 401 로 끝났을 때 그 순간의 쓰던 글을 맡기려고 최신 값을 들고 있는다
  const latest = useRef({ form, picked, loadedOk: false });
  latest.current = { form, picked, loadedOk: loaded.kind === 'ok' };
  useEffect(() => {
    onFinished(done !== null);
  }, [done, onFinished]);
  useEffect(() => {
    // 새 글은 한 번 되살렸으면 더는 들고 있지 않는다. 고치던 글은 글을 불러온 뒤에 지운다 — 불러오기가 실패해도 다시 시도하면 되살린다
    if (!editing) clearDraft(null);
    mounted.current = true;
    return () => {
      mounted.current = false;
      // 시간 초과가 있었던 글은 그 뒤에 더 고친 글 · 사진을 떠날 때 다시 맡긴다 — 옛 값이 되살아나지 않게 (#1243)
      const l = leaving.current;
      const f = latest.current.form;
      if (unsureRef.current && member && !l.done && (!editing || (l.ok && editId !== null))) {
        if (keepDraft(l.boardId, f, photosRef.current.snapshot(), true)) photosRef.current.keep();
      }
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 열 때와 떠날 때 한 번씩만 돈다 — 떠날 때 필요한 최신 값은 latest · ref 로 읽는다
  }, []);

  // 고치기 — 고칠 글을 불러온다(조회 수는 올리지 않는다). 본인 글이 아니면 폼을 열지 않는다.
  useEffect(() => {
    if (!editing) return;
    let alive = true;
    setLoaded({ kind: 'loading' });
    if (editId === null || editId <= 0) {
      setLoaded({ kind: 'missing' });
      return;
    }
    getPost(editId, false)
      .then((post) => {
        if (!alive) return;
        if (!post.mine) return setLoaded({ kind: 'forbidden' });
        // 세션이 끝나 맡겨 둔 고치던 내용이 있으면 그것을 그대로 둔다
        if (!restored) {
          setForm({ title: post.title, content: post.content });
          setPicked(post.boardId);
        }
        clearDraft(editId); // 되살린 내용은 이제 화면이 들고 있다 — 이 글의 것만 지운다
        if (!restored) photos.load(post.images ?? []); // 글에 붙어 있던 사진 (#1118) — 되살린 글이면 그때 담아 둔 사진이 먼저다
        setLoaded({ kind: 'ok', post });
      })
      .catch((e: Error) => {
        if (alive) setLoaded(e instanceof ApiError && e.status === 404 ? { kind: 'missing' } : { kind: 'error', message: e.message });
      });
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 글 번호 · 다시 시도가 바뀔 때만 불러온다 — restored 는 열 때 값이면 되고 photos 는 매번 새 객체라 넣으면 불러오기가 되풀이된다
  }, [editing, editId, reload]);

  useEffect(() => {
    let alive = true;
    setBoardError('');
    listBoards()
      .then((r) => alive && setBoards(r))
      .catch((e: Error) => {
        // 세션이 끝났으면 로그인 화면으로 가니 쓰던 글을 맡겨 둔다 — 게시판을 아직 못 골랐어도(boardId 없음) 되살아난다
        const { form: f, picked: p, loadedOk } = latest.current;
        // 아무것도 안 썼으면 맡기지 않는다 — 안 그러면 「쓰던 글을 되살렸습니다」가 빈 글로 나온다. 고치던 글은 글을 불러온 뒤의 것만.
        // 사진은 ref 로 읽는 snapshot 으로 본다 — 이 안의 photos.items 는 요청을 보낼 때의 옛 값이다 (#1287)
        const snap = photos.snapshot();
        if (
          e instanceof ApiError &&
          e.status === 401 &&
          (!editing || (loadedOk && editId !== null)) &&
          (f.title.trim() !== '' || f.content.trim() !== '' || snap.photos.length > 0)
        ) {
          if (keepDraft(p, f, snap, unsureRef.current)) photos.keep(); // 되살릴 사진이니 버리지 않는다
        }
        if (alive) setBoardError(e.message);
      });
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps -- tick(다시 시도)이 바뀔 때만 게시판을 다시 불러온다 — 안에서 읽는 다른 값 때문에 되풀이하지 않는다 (사진은 snapshot 이 ref 로 읽는다)
  }, [tick]);

  // 쓸 수 있는 게시판 중에서만 고른 것으로 친다 — 그렇지 않으면 첫 번째
  const writable = boards?.filter((b) => b.writable) ?? [];
  // 고치기는 글이 있는 게시판을 저절로 다른 곳으로 바꾸지 않는다 — 지금 쓸 수 없는 게시판이면 회원이 직접 고를 때까지 비워 둔다
  const pickedBoard = boards?.find((b) => b.id === picked);
  // 쓸 수 없는 게시판(공지 등)의 주소로 바로 들어왔으면 다른 게시판을 저절로 고르지 않는다 — 이유를 알리고 직접 고르게 한다 (#1243)
  const blocked = !editing && pickedBoard !== undefined && !pickedBoard.writable ? pickedBoard : null;
  const boardId = editing ? (pickedBoard?.writable ? pickedBoard.id : null) : blocked ? null : (writable.find((b) => b.id === picked)?.id ?? writable[0]?.id ?? null);
  leaving.current = { boardId, ok: loaded.kind === 'ok', done: done !== null };
  const postBoardName = loaded.kind === 'ok' ? loaded.post.boardName : '';
  const boardName = boards?.find((b) => b.id === boardId)?.name ?? (editing ? postBoardName : '');
  const mustPick = editing && boards !== null && !boardError && boardId === null;
  const noTitle = form.title.trim() === '';
  const noContent = form.content.trim() === '';
  const titleCount = countChars(form.title);
  const contentCount = CONTENT_MAX - contentLeft(form.content);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (inflight.current || boardId === null) return;
    if (noTitle || noContent) {
      setTried(true);
      return;
    }
    if (photos.uploading) {
      setError('사진을 올리는 중이에요. 잠깐만 기다려 주세요');
      return;
    }
    inflight.current = true;
    setError('');
    setBusy(true);
    photos.beginSave(); // 요청이 나가 있는 동안에는 화면을 떠나도 사진을 버리지 않는다
    try {
      const post = editing && editId !== null ? await updatePost(editId, { ...form, boardId, imageIds: photos.ids }) : await createPost({ ...form, boardId, imageIds: photos.ids });
      clearDraft(editing ? editId : null);
      unsureRef.current = false;
      photos.endSave(true);
      // 응답이 늦어 이미 다른 화면으로 옮겨 갔으면 화면을 끌고 가지 않는다
      if (mounted.current) setDone({ kind: editing ? 'edited' : 'posted', postId: post.id, boardName: post.boardName });
    } catch (err) {
      // 세션이 끝났으면 로그인 화면으로 가게 되니 쓰던 새 글을 메모리에 맡겨 둔다
      if (err instanceof ApiError && err.status === 401) {
        if (keepDraft(boardId, form, photos.snapshot(), unsureRef.current)) photos.keep();
      }
      // 시간 안에 응답이 없었다 — 서버가 받았는지 모른다. 쓰던 글 · 사진을 맡겨 두고(사진은 버리지 않는다) 다시 들어오면 되살리며 먼저 확인하게 한다 (#1243)
      if (err instanceof TimeoutError && member) {
        unsureRef.current = true;
        keepDraft(boardId, form, photos.snapshot(), true);
        photos.keep(); // 서버가 사진을 글에 붙였을 수 있다 — 맡기지 않는 때에도 버리지 않는다
      }
      photos.endSave(false); // 실패가 확인됐다 — 이미 떠난 화면이면 이제 올린 사진을 버린다(되살릴 것이면 keep 으로 남김)
      if (mounted.current) {
        // 시간 안에 응답이 없었다 — 서버가 이미 받았을 수 있다. 자동으로 다시 보내지 않고 확인하게 한다 (#1243)
        if (err instanceof TimeoutError) {
          setError(
            editing
              ? '서버 응답이 늦어요. 저장됐을 수 있으니 글을 열어 확인한 뒤 다시 저장해 주세요'
              : '서버 응답이 늦어요. 글이 올라갔을 수 있으니 내 정보의 「내 활동」에서 확인한 뒤 다시 올려 주세요',
          );
        } else setError((err as Error).message);
      }
    } finally {
      forgetPostLists(queryClient); // 올렸거나 · 고쳤거나 · 지웠거나 · 응답이 늦어 모르는 경우 모두 — 받아 둔 목록을 믿지 않는다 (#1250)
      inflight.current = false;
      if (mounted.current) setBusy(false);
    }
  };

  const remove = async () => {
    if (inflight.current || editId === null) return;
    inflight.current = true;
    setError('');
    setAskError('');
    setBusy(true);
    try {
      await deletePost(editId);
      clearDraft(editId);
      markGone(editId); // 뒤로 가기로 지운 글 화면이 다시 나오지 않게 (#1243)
      if (mounted.current) {
        setAsking(false);
        setDone({ kind: 'gone' });
      }
    } catch (err) {
      if (err instanceof ApiError && err.status === 404) {
        // 찾을 수 없다 — 지운 것이라고 단정하지 않는다(숨긴 게시판의 글일 수 있다) · 지운 글로 기억하지 않는다 (#1243)
        if (mounted.current) {
          setFlash('글이 없어요. 이미 지워졌을 수 있어요');
          navigate(from ?? '/boards', { replace: true });
        }
      } else if (mounted.current) {
        if (err instanceof TimeoutError)
          setAskError(err.message); // 창 안에 안내하고 닫을 수 있다
        else {
          setAsking(false);
          setError((err as Error).message);
        }
      }
    } finally {
      forgetPostLists(queryClient); // 올렸거나 · 고쳤거나 · 지웠거나 · 응답이 늦어 모르는 경우 모두 — 받아 둔 목록을 믿지 않는다 (#1250)
      inflight.current = false;
      if (mounted.current) setBusy(false);
    }
  };

  // 되살린 글을 「버리기」 (#1287) — 새 글은 빈 칸으로, 고치기는 지금 글의 내용으로. 새로 올린 사진은 버린다
  const discard = () => {
    clearDraft(editing ? editId : null);
    unsureRef.current = false;
    for (const it of photos.items) if (!it.attached) photos.remove(it.key);
    if (loaded.kind === 'ok') {
      setForm({ title: loaded.post.title, content: loaded.post.content });
      setPicked(loaded.post.boardId);
      photos.load(loaded.post.images ?? []);
    } else setForm({ title: '', content: '' });
    setRestored(null);
    setTried(false);
    setError('');
  };

  // 새로 고침 · 탭 닫기 전에 브라우저가 묻게 한다 (#1287) — 잃을 것이 있을 때만. 고치기는 원래 글에서 바뀐 것이 있을 때
  const attachedIds = loaded.kind === 'ok' ? (loaded.post.images ?? []).map((i) => i.id).join() : '';
  const dirty =
    !done &&
    (editing
      ? loaded.kind === 'ok' &&
        (form.title !== loaded.post.title || form.content !== loaded.post.content || picked !== loaded.post.boardId || photos.uploading || photos.ids.join() !== attachedIds)
      : !noTitle || !noContent || photos.items.length > 0);
  useEffect(() => {
    if (!dirty) return;
    const ask = (e: BeforeUnloadEvent) => {
      e.preventDefault();
      e.returnValue = ''; // 옛 브라우저
    };
    window.addEventListener('beforeunload', ask);
    return () => window.removeEventListener('beforeunload', ask);
  }, [dirty]);

  if (editing && navType === 'POP' && isGone(editId) && !done) return <Navigate to={from ?? '/boards'} replace />;
  if (editing && loaded.kind === 'loading') return <p className="py-10 text-center text-ink-mute">불러오는 중…</p>;
  if (editing && loaded.kind === 'missing') return <Notice title="글이 없습니다" detail="지워졌거나 주소가 잘못되었습니다." />;
  if (editing && loaded.kind === 'forbidden') return <Notice title="고칠 수 없는 글입니다" detail="본인이 쓴 글만 고칠 수 있습니다." />;
  if (editing && loaded.kind === 'error') {
    return (
      <div className="flex flex-col items-center gap-3">
        <Notice title="글을 불러오지 못했습니다" detail={loaded.message} />
        <Button type="button" onClick={() => setReload((n) => n + 1)}>
          다시 시도
        </Button>
      </div>
    );
  }

  const cardCls = 'glass-card min-w-0 p-5 xs:p-9 lg:flex-[999_1_560px]';
  // 고친 뒤 · 새 글 뒤의 「내 글 보기」에서 「목록」이 온 곳으로 가게 — 온 곳을 모르면 그 글의 게시판 (#1243)
  const listAfter = (boardOf: number | null) => from ?? (boardOf !== null ? `/boards?board=${boardOf}` : '/boards');
  const backTo = editing && editId !== null ? `/posts/${editId}` : boardId !== null ? `/boards?board=${boardId}` : '/boards';

  return (
    <div className="flex flex-col gap-6 lg:flex-row lg:items-start">
      <section className={cn(cardCls, 'flex flex-col gap-[22px]')}>
        {done ? (
          <div className="pop flex flex-col items-center gap-3.5 py-16 text-center">
            <span className="inline-flex size-[84px] items-center justify-center rounded-full bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)]">
              <Check size={42} strokeWidth={3} className="text-white" aria-hidden="true" />
            </span>
            <h1 className="text-[26px] font-black tracking-[-0.03em]">
              {done.kind === 'gone' ? '글을 지웠어요' : done.kind === 'edited' ? '고친 내용을 저장했어요' : '글을 올렸어요'}
            </h1>
            <p className="text-ink-sub">
              {done.kind === 'gone' ? '지운 글은 목록에서 사라졌어요. 댓글과 사진도 함께 정리했어요.' : `${done.boardName} 게시판에서 동료들이 볼 수 있어요.`}
            </p>
            <Link
              to={done.kind === 'gone' ? (from ?? '/boards') : `/posts/${done.postId}`}
              replace={done.kind === 'gone'}
              state={done.kind === 'gone' ? undefined : { from: listAfter(boardId) }}
              className="mt-2 inline-flex h-[50px] items-center rounded-2xl bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)] px-6 font-extrabold text-white shadow-[0_10px_24px_#5b5bf755]"
            >
              {done.kind === 'gone' ? '목록으로' : '내 글 보기'}
            </Link>
          </div>
        ) : (
          <form onSubmit={submit} noValidate className="flex flex-col gap-[22px]">
            {restored && (
              <p role="status" className="text-sm font-semibold text-amber-800">
                {restored.unsure
                  ? `서버 응답이 늦었던 ${editing ? '고치던' : '쓰던'} 글을 되살렸습니다 · ${editing ? '저장됐을 수 있으니 글을 열어' : '올라갔을 수 있으니 내 정보의 「내 활동」에서'} 먼저 확인한 뒤 ${editing ? '저장' : '올려'} 주세요`
                  : `로그인이 끝나기 전에 ${editing ? '고치던' : '쓰던'} 글을 되살렸습니다`}
                {restored.photosLost ? ' · 사진은 다시 넣어 주세요' : ''}
                <button
                  type="button"
                  disabled={busy}
                  onClick={discard}
                  className="ml-2 h-9 rounded-[10px] bg-ink/5 px-3 text-[13px] font-bold text-ink hover:bg-ink/10 disabled:opacity-50"
                >
                  버리기
                </button>
              </p>
            )}
            <h1 className="text-[28px] font-black tracking-[-0.03em]">{editing ? '글 고치기' : '새 글 쓰기'}</h1>

            <div className="flex flex-col gap-2">
              <span className="text-sm font-bold" id="board-label">
                어디에 쓸까요?
              </span>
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
                          'inline-flex h-11 items-center gap-2 rounded-full border-[1.5px] px-[18px] text-[15px] font-bold',
                          b.id === boardId ? 'border-accent bg-accent/[0.08]' : 'border-ink/12 bg-white hover:bg-white/70',
                        )}
                      >
                        <span aria-hidden="true" className="size-2 rounded-full" style={{ background: boardDot(b.name) }} />
                        {b.name}
                      </button>
                    ) : (
                      <button
                        key={b.id}
                        type="button"
                        disabled
                        title="관리자만 쓸 수 있습니다"
                        className="inline-flex h-11 cursor-not-allowed items-center gap-2 rounded-full border-[1.5px] border-ink/10 bg-ink/[0.03] px-[18px] text-[15px] font-bold opacity-50"
                      >
                        <Lock size={15} aria-hidden="true" />
                        {b.name} · 관리자만
                      </button>
                    ),
                  )}
                </div>
              )}
              {blocked && (
                <p role="status" className="text-[13px] font-bold text-amber-800">
                  「{blocked.name}」 게시판에는 글을 쓸 수 없어요{blocked.adminOnly ? ' (관리자만 쓸 수 있어요)' : ''}. 올릴 게시판을 직접 골라 주세요.
                </p>
              )}
              {mustPick && (
                <p role="status" className="text-[13px] font-bold text-amber-800">
                  이 글은 지금 「{postBoardName}」 게시판에 있어요. 지금은 그곳에 쓸 수 없어서, 저장하려면 옮길 게시판을 직접 골라 주세요.
                </p>
              )}
            </div>

            <div className="flex flex-col gap-2">
              <div className="flex justify-between text-sm">
                <label htmlFor="w-title" className="font-bold">
                  제목
                </label>
                <span className={titleCount >= TITLE_MAX ? 'text-[#b4232f]' : 'text-[#5a6472]'}>
                  {titleCount} / {TITLE_MAX}
                </span>
              </div>
              <div className={cn(box, 'flex h-[54px] items-center px-4', lineOf(tried && noTitle))}>
                <input
                  id="w-title"
                  value={form.title}
                  onChange={(e) => setForm({ ...form, title: cutChars(e.target.value, TITLE_MAX) })}
                  placeholder="한눈에 알 수 있게 적어 주세요"
                  aria-invalid={tried && noTitle}
                  className="w-full bg-transparent text-lg font-bold outline-none placeholder:font-medium placeholder:text-ink-mute"
                />
              </div>
              {tried && noTitle && (
                <span role="alert" className="text-[13px] font-bold text-[#b4232f]">
                  제목을 적어 주세요
                </span>
              )}
            </div>

            <div className="flex flex-col gap-2">
              <div className="flex justify-between text-sm">
                <label htmlFor="w-text" className="font-bold">
                  내용
                </label>
                <span className="text-[#5a6472]">
                  {contentCount.toLocaleString('ko-KR')} / {CONTENT_MAX.toLocaleString('ko-KR')}
                </span>
              </div>
              <div className={cn(box, 'p-4', lineOf(tried && noContent))}>
                <textarea
                  id="w-text"
                  rows={11}
                  value={form.content}
                  onChange={(e) => setForm({ ...form, content: cutContent(e.target.value) })}
                  placeholder="동료에게 말하듯 편하게 적어 주세요"
                  aria-invalid={tried && noContent}
                  className="block w-full resize-y bg-transparent text-base leading-[1.75] outline-none placeholder:text-ink-mute"
                />
              </div>
              {tried && noContent && (
                <span role="alert" className="text-[13px] font-bold text-[#b4232f]">
                  내용을 적어 주세요
                </span>
              )}
            </div>

            <PhotoPicker photos={photos} disabled={busy} />

            {error && (
              <p role="alert" className="break-words text-danger">
                {error}
              </p>
            )}
            <div className="flex flex-wrap items-center gap-2.5 pt-1">
              {editing && (
                <button
                  type="button"
                  disabled={busy}
                  onClick={() => {
                    setAskError('');
                    setAsking(true);
                  }}
                  className="h-[52px] rounded-2xl bg-[#ffeef0] px-5 font-extrabold text-[#b4232f] disabled:opacity-50"
                >
                  글 삭제
                </button>
              )}
              <Link
                to={backTo}
                state={editing ? { from: listAfter(loaded.kind === 'ok' ? loaded.post.boardId : null) } : undefined}
                className="ml-auto inline-flex h-[52px] items-center rounded-2xl border-[1.5px] border-ink/12 bg-white px-[22px] font-bold"
              >
                취소
              </Link>
              <button
                type="submit"
                disabled={busy || boardId === null || photos.uploading}
                className="h-[52px] rounded-2xl bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)] px-7 font-extrabold text-white shadow-[0_10px_24px_#5b5bf755] disabled:opacity-50"
              >
                {editing ? '고친 내용 저장' : '올리기'}
              </button>
            </div>
          </form>
        )}
      </section>

      {!done && (
        <aside className="flex w-full min-w-0 flex-col gap-4 lg:w-auto lg:max-w-[330px] lg:flex-[1_1_280px]">
          <h2 className="mx-1 mt-1 text-[15px] font-extrabold">목록에서는 이렇게 보여요</h2>
          <div className="glass-card flex min-w-0 flex-col gap-2.5 p-5">
            <div className="flex items-center gap-2 text-[13px]">
              <Avatar name={member?.nickname ?? '?'} photo={member?.photo} className="size-8 text-sm" />
              <b className="min-w-0 truncate">{member?.nickname}</b>
              <span className="shrink-0 text-[#5a6472]">· 방금</span>
              {boardName && (
                <span className="ml-auto shrink-0 rounded-[9px] px-[9px] py-1 text-xs font-extrabold" style={boardTone(boardName)}>
                  {boardName}
                </span>
              )}
            </div>
            <b className="break-words text-[17px] leading-snug [overflow-wrap:anywhere]">{clip(form.title.trim() || '제목이 여기에 보여요', 60)}</b>
            <span className="text-sm leading-relaxed text-ink-sub [overflow-wrap:anywhere]">{clip(form.content.trim() || '내용 앞부분이 여기에 보여요', 90)}</span>
            {photos.items.length > 0 && (
              <span className="inline-flex items-center gap-1.5 text-[13px] font-bold text-[#00704f]">
                <svg aria-hidden="true" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                  <rect x="3" y="5" width="18" height="14" rx="3" />
                  <circle cx="9" cy="10" r="1.6" />
                  <path d="M21 16l-5-5-8 8" />
                </svg>
                사진 {photos.items.length}장
              </span>
            )}
          </div>
          <p className="mx-1 text-[13px] leading-relaxed text-ink-sub">이름은 닉네임으로 저절로 들어가요. 올린 글은 나만 고치거나 지울 수 있어요.</p>
        </aside>
      )}

      {asking && (
        <ConfirmDialog
          title="이 글을 지울까요?"
          text="댓글과 사진도 함께 사라지고 되돌릴 수 없어요."
          cancelLabel="그대로 두기"
          okLabel="지우기"
          busy={busy}
          error={askError}
          onCancel={() => {
            setAsking(false);
            setAskError('');
          }}
          onOk={remove}
        />
      )}
    </div>
  );
}
