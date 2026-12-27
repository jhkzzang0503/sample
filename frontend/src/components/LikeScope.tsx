import { createContext, ReactNode, useContext, useEffect, useRef, useState } from 'react';
import { getPost, reactPost, unreactPost, ReactionKind, ReactionState, TimeoutError } from '@/api';

/** 한 글의 반응 — 내 반응(없으면 null)과 종류별 개수 */
export type Reactions = { my: ReactionKind | null } & Record<ReactionKind, number>;

type LikeValue = {
  my: ReactionKind | null;
  counts: Record<ReactionKind, number>;
  /** 방금 눌러 움직이는 종류 */
  burst: ReactionKind | null;
  toggle: (kind: ReactionKind) => void;
};

const LikeContext = createContext<LikeValue | null>(null);

type Props = {
  postId: number;
  initial: Reactions;
  /** 안내 한 줄 (실패했을 때) */
  onNotice?: (text: string) => void;
  /** 반응 요청이 실패했을 때(이 범위가 이미 사라진 뒤여도 부른다) — 홈이 카드가 사라진 뒤의 실패도 안내하려고 쓴다 (#1122). */
  onFailed?: (message: string) => void;
  children: ReactNode;
};

/** 지금 서버로 가는 중인 반응 요청들 (#1122) — 화면을 떠나도 끝까지 가므로 다른 화면의 글 받기가 이것을 기다릴 수 있다. */
const inflight = new Set<Promise<void>>();

/**
 * 진행 중인 반응 요청이 모두 끝나기를 기다린다 — 없으면 바로, 오래 걸리면(기본 3초) 더 기다리지 않는다.
 * 홈이 글 목록을 요청하기 전에 불러서, 받은 목록이 방금 누른 반응을 이미 담게 한다.
 */
export function whenReactionsSettled(timeoutMs = 3000): Promise<void> {
  if (inflight.size === 0) return Promise.resolve();
  return new Promise((resolve) => {
    const timer = window.setTimeout(resolve, timeoutMs);
    void Promise.allSettled([...inflight]).then(() => {
      window.clearTimeout(timer);
      resolve();
    });
  });
}

const fromServer = (r: ReactionState): Reactions => ({ my: r.myReaction, LIKE: r.likeCount, HELPFUL: r.helpfulCount, FUNNY: r.funnyCount });

/**
 * 한 글의 반응 상태와 요청 (#1116 · #1121) — 이 안의 반응 단추(LikeButton)는 몇 개든 같은 상태를 나눠 쓴다
 * (글 아래 반응 줄 3개 · 모바일 하단 바의 공감). 글이 바뀌면 부르는 쪽이 key 로 새로 만든다.
 * 한 사람 한 글 하나 — 다른 반응을 누르면 바뀌고, 내 것을 다시 누르면 취소된다.
 * 누르면 바로 바뀌어 보이고, 요청은 한 번에 하나만 보낸다 — 요청 중에 또 누르면 마지막에 원하는 상태만 기억했다가
 * 끝난 뒤 맞춘다. 화면을 떠나도 그 마지막 요청은 끝까지 보낸다(떠난 뒤에는 화면 갱신 · 안내만 막는다).
 * 실패하면 서버가 마지막으로 알려 준 상태로 되돌린다.
 */
export function LikeScope({ postId, initial, onNotice, onFailed, children }: Props) {
  const [view, setView] = useState<Reactions>(initial);
  const [burst, setBurst] = useState<ReactionKind | null>(null);
  const server = useRef<Reactions>(initial); // 서버가 마지막으로 알려 준 상태
  const want = useRef<ReactionKind | null>(initial.my); // 지금 사람이 바라는 반응
  const sending = useRef(false);
  const mounted = useRef(true);
  const burstTimer = useRef<number | undefined>(undefined);
  const notice = useRef(onNotice);
  notice.current = onNotice;
  const failed = useRef(onFailed);
  failed.current = onFailed;

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      window.clearTimeout(burstTimer.current);
    };
  }, []);

  const run = async () => {
    sending.current = true;
    try {
      // 서버 상태가 바라는 것과 다르면 맞춘다 — 요청 중에 더 눌렀으면 끝난 뒤 한 번 더. 화면을 떠났어도 계속한다.
      while (server.current.my !== want.current) {
        const target = want.current;
        const res = fromServer(await (target ? reactPost(postId, target) : unreactPost(postId)));
        server.current = res;
        if (mounted.current && res.my === want.current) setView(res); // 아니면 더 눌렀다 — 보이는 값은 두고 이어서 맞춘다
      }
    } catch (e) {
      // 시간 안에 응답이 없었다 — 반영됐는지 모른다. 서버의 지금 상태를 다시 읽어 맞춘다 (#1243)
      if (e instanceof TimeoutError) {
        try {
          const p = await getPost(postId, false);
          server.current = { my: p.myReaction ?? null, LIKE: p.likeCount, HELPFUL: p.helpfulCount ?? 0, FUNNY: p.funnyCount ?? 0 };
        } catch {
          // 다시 읽지도 못했다 — 아는 마지막 상태로 되돌린다
        }
      }
      want.current = server.current.my;
      const message = (e as Error).message || '반응하지 못했어요';
      if (mounted.current) {
        setView(server.current);
        notice.current?.(message);
      }
      failed.current?.(message);
    } finally {
      sending.current = false;
    }
  };
  const flush = () => {
    if (sending.current) return;
    const p = run(); // 스스로 오류를 삼키므로 거절되지 않는다
    inflight.add(p);
    void p.finally(() => inflight.delete(p));
  };

  const toggle = (kind: ReactionKind) => {
    const next = want.current === kind ? null : kind;
    const prev = want.current;
    want.current = next;
    setView((v) => {
      const n = { ...v, my: next };
      if (prev) n[prev] = Math.max(0, n[prev] - 1);
      if (next) n[next] += 1;
      return n;
    });
    if (next) {
      setBurst(next);
      window.clearTimeout(burstTimer.current);
      burstTimer.current = window.setTimeout(() => setBurst(null), 600);
    }
    flush();
  };

  const { my, ...counts } = view;
  return <LikeContext.Provider value={{ my, counts, burst, toggle }}>{children}</LikeContext.Provider>;
}

export function useLike(): LikeValue {
  const v = useContext(LikeContext);
  if (!v) throw new Error('LikeButton 은 LikeScope 안에서 쓴다');
  return v;
}
