import { createContext, ReactNode, useContext, useEffect, useRef, useState } from 'react';
import { reactPost, unreactPost, ReactionKind, ReactionState } from '@/api';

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
  /**
   * 홈처럼 같은 글의 카드가 화면 안에서 다시 만들어질 수 있는 곳이 쓴다 (#1122).
   * onIntent — 사람이 누른 직후 보이는 상태. onSettled — 요청이 모두 끝나 서버와 같아진 상태(실패해서 되돌린 것도 포함).
   * 화면을 떠나 이 범위가 사라진 뒤에 끝난 요청도 부른다.
   */
  onIntent?: (r: Reactions) => void;
  onSettled?: (r: Reactions, error?: string) => void;
  children: ReactNode;
};

const fromServer = (r: ReactionState): Reactions => ({ my: r.myReaction, LIKE: r.likeCount, HELPFUL: r.helpfulCount, FUNNY: r.funnyCount });

/**
 * 한 글의 반응 상태와 요청 (#1116 · #1121) — 이 안의 반응 단추(LikeButton)는 몇 개든 같은 상태를 나눠 쓴다
 * (글 아래 반응 줄 3개 · 모바일 하단 바의 공감). 글이 바뀌면 부르는 쪽이 key 로 새로 만든다.
 * 한 사람 한 글 하나 — 다른 반응을 누르면 바뀌고, 내 것을 다시 누르면 취소된다.
 * 누르면 바로 바뀌어 보이고, 요청은 한 번에 하나만 보낸다 — 요청 중에 또 누르면 마지막에 원하는 상태만 기억했다가
 * 끝난 뒤 맞춘다. 화면을 떠나도 그 마지막 요청은 끝까지 보낸다(떠난 뒤에는 화면 갱신 · 안내만 막는다).
 * 실패하면 서버가 마지막으로 알려 준 상태로 되돌린다.
 */
export function LikeScope({ postId, initial, onNotice, onIntent, onSettled, children }: Props) {
  const [view, setView] = useState<Reactions>(initial);
  const viewRef = useRef<Reactions>(initial); // 지금 보이는 상태 — onIntent 에 알릴 값
  const [burst, setBurst] = useState<ReactionKind | null>(null);
  const server = useRef<Reactions>(initial); // 서버가 마지막으로 알려 준 상태
  const want = useRef<ReactionKind | null>(initial.my); // 지금 사람이 바라는 반응
  const sending = useRef(false);
  const mounted = useRef(true);
  const burstTimer = useRef<number | undefined>(undefined);
  const notice = useRef(onNotice);
  notice.current = onNotice;
  const intent = useRef(onIntent);
  intent.current = onIntent;
  const settled = useRef(onSettled);
  settled.current = onSettled;
  const show = (v: Reactions) => {
    viewRef.current = v;
    setView(v);
  };

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      window.clearTimeout(burstTimer.current);
    };
  }, []);

  const flush = async () => {
    if (sending.current) return;
    sending.current = true;
    let failed: string | undefined;
    try {
      // 서버 상태가 바라는 것과 다르면 맞춘다 — 요청 중에 더 눌렀으면 끝난 뒤 한 번 더. 화면을 떠났어도 계속한다.
      while (server.current.my !== want.current) {
        const target = want.current;
        const res = fromServer(await (target ? reactPost(postId, target) : unreactPost(postId)));
        server.current = res;
        if (mounted.current && res.my === want.current) show(res); // 아니면 더 눌렀다 — 보이는 값은 두고 이어서 맞춘다
      }
    } catch (e) {
      want.current = server.current.my;
      failed = (e as Error).message || '반응하지 못했어요';
      if (mounted.current) {
        show(server.current);
        notice.current?.(failed);
      }
    } finally {
      sending.current = false;
      // 끝났다 — 이 범위가 이미 사라졌어도 알린다(홈은 이 값으로 다시 만든 카드를 맞춘다)
      settled.current?.(server.current, failed);
    }
  };

  const toggle = (kind: ReactionKind) => {
    const next = want.current === kind ? null : kind;
    const prev = want.current;
    want.current = next;
    const n = { ...viewRef.current, my: next };
    if (prev) n[prev] = Math.max(0, n[prev] - 1);
    if (next) n[next] += 1;
    show(n);
    intent.current?.(n);
    if (next) {
      setBurst(next);
      window.clearTimeout(burstTimer.current);
      burstTimer.current = window.setTimeout(() => setBurst(null), 600);
    }
    void flush();
  };

  const { my, ...counts } = view;
  return <LikeContext.Provider value={{ my, counts, burst, toggle }}>{children}</LikeContext.Provider>;
}

export function useLike(): LikeValue {
  const v = useContext(LikeContext);
  if (!v) throw new Error('LikeButton 은 LikeScope 안에서 쓴다');
  return v;
}
