import { useCallback, useEffect, useRef, useState } from 'react';
import { ApiError, currentAuthGen } from '@/api/http';
import { getNewHomeCards, getNewPosts, type HomeCard } from '@/api/home';
import { cn } from '@/lib/utils';

/** 새 글을 확인하는 간격 — 알림 확인과 같은 30초 (#1123). */
export const NEW_POSTS_POLL_MS = 30_000;
/** 서버가 한 번에 돌려주는 최대 수 — 이만큼 오면 「이상」으로 적는다. */
export const NEW_POSTS_MAX = 20;

type Shown = { posts: HomeCard[]; latestId: number } | null;

/**
 * 홈을 보는 동안의 새 글 (#1123).
 * - 기준 번호는 홈에 들어와 처음 받은 목록의 latestId. 알림을 누르거나 닫아야 앞으로 간다 — 정렬을 바꿔도 알림이 사라지지 않는다.
 * - 화면이 보이는 동안 30초마다 확인하고, 숨었다 돌아오면 바로 한 번 더 확인한다. 실패하면 화면은 그대로 두고 다음 때 다시 한다.
 * - 확인이 401 이면 멈춘다(로그인 화면으로 옮기지 않는다). 화면으로 돌아오거나 목록을 새로 받으면 다시 돈다.
 * - 지금 목록에 이미 있는 글은 알리지 않는다.
 * loadKey 는 목록을 새로 받을 때마다 달라지는 값 — 누른 뒤 목록이 바뀌었으면 늦은 답을 버린다.
 */
export function useNewPosts(shown: Shown, loadKey: string, onAdd: (posts: HomeCard[]) => void) {
  const [found, setFound] = useState<{ id: number; author: string }[]>([]);
  const [ready, setReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const [added, setAdded] = useState<{ all: number[]; last: number[] }>({ all: [], last: [] });
  const cursor = useRef<number | null>(null);
  const stopped = useRef(false);
  const checking = useRef(false);
  const adding = useRef(false);
  const alive = useRef(true);
  const topRef = useRef<HTMLDivElement>(null);

  const shownIds = new Set(shown?.posts.map((p) => p.id));
  const pending = shown ? found.filter((p) => !shownIds.has(p.id)) : [];
  // 요청이 끝났을 때 견줄 「지금」의 값
  const now = useRef({ shownIds, loadKey, onAdd });
  now.current = { shownIds, loadKey, onAdd };

  useEffect(() => {
    alive.current = true;
    return () => {
      alive.current = false;
    };
  }, []);

  const latestId = shown?.latestId;
  useEffect(() => {
    if (latestId === undefined) return;
    stopped.current = false; // 목록을 받았다 — 로그인이 살아 있다
    if (cursor.current === null) cursor.current = latestId;
    setReady(true);
  }, [latestId, loadKey]);

  const check = useCallback(async () => {
    const after = cursor.current;
    if (after === null || document.hidden || stopped.current || checking.current) return;
    checking.current = true;
    const gen = currentAuthGen();
    try {
      const r = await getNewPosts(after);
      // 그 사이 화면을 떠났거나 · 누르거나 닫아 기준이 바뀌었거나 · 로그인이 바뀌었으면 버린다
      if (alive.current && after === cursor.current && gen === currentAuthGen()) setFound(r.posts);
    } catch (e) {
      if (e instanceof ApiError && e.status === 401) stopped.current = true;
    } finally {
      checking.current = false;
    }
  }, []);

  useEffect(() => {
    if (!ready) return;
    const timer = window.setInterval(() => void check(), NEW_POSTS_POLL_MS);
    const onVisible = () => {
      if (document.hidden) return;
      stopped.current = false;
      void check();
    };
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
    };
  }, [ready, check]);

  /** 기준을 이 번호들 뒤로 옮기고 알림을 거둔다 — 그보다 새 글이 와야 다시 뜬다. */
  const passed = (ids: number[]) => {
    cursor.current = Math.max(cursor.current ?? 0, ...ids);
    setFound([]);
    setFailed(false);
  };

  const open = async () => {
    const after = cursor.current;
    if (after === null || adding.current) return;
    adding.current = true;
    setBusy(true);
    setFailed(false);
    const key = now.current.loadKey;
    const ids = pending.map((p) => p.id);
    try {
      const r = await getNewHomeCards(after);
      if (!alive.current || key !== now.current.loadKey) return;
      const cards = r.posts.filter((p) => !now.current.shownIds.has(p.id));
      passed([...ids, ...r.posts.map((p) => p.id)]);
      if (cards.length === 0) return; // 그 사이 모두 지워지거나 숨겨졌다
      const newIds = cards.map((p) => p.id);
      setAdded((a) => ({ all: [...a.all, ...newIds], last: newIds }));
      now.current.onAdd(cards);
      const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
      topRef.current?.scrollIntoView?.({ behavior: still ? 'auto' : 'smooth', block: 'start' });
      topRef.current?.focus({ preventScroll: true });
    } catch {
      if (alive.current) setFailed(true); // 알림은 남긴다 — 다시 누를 수 있다
    } finally {
      adding.current = false;
      if (alive.current) setBusy(false);
    }
  };

  return {
    count: pending.length,
    more: found.length >= NEW_POSTS_MAX,
    author: pending[0]?.author ?? '',
    busy,
    failed,
    topRef,
    open: () => void open(),
    dismiss: () => passed(pending.map((p) => p.id)),
    /** 카드의 움직임 · 테두리 — 더해진 글은 톡 들어오고(한 번), 방금 더한 것만 강조색 테두리. */
    cardClass: (id: number) => cn(added.all.includes(id) ? 'pop-in' : 'rise', added.last.includes(id) && 'border-accent'),
  };
}
