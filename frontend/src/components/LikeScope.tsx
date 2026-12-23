import { createContext, ReactNode, useContext, useEffect, useRef, useState } from 'react';
import { LikeState, likeComment, likePost, unlikeComment, unlikePost } from '@/api';

type LikeValue = { liked: boolean; count: number; burst: boolean; toggle: () => void };

const LikeContext = createContext<LikeValue | null>(null);

type Props = {
  /** 공감 대상 — 글(기본) 또는 댓글 (#1119). 요청 주소만 다르고 규칙은 같다. */
  target?: 'post' | 'comment';
  /** 글 번호 · 댓글이면 댓글 번호 */
  postId: number;
  liked: boolean;
  count: number;
  /** 안내 한 줄 (실패했을 때) */
  onNotice?: (text: string) => void;
  children: ReactNode;
};

/**
 * 한 글의 공감 상태와 요청 (#1116) — 이 안의 공감 단추(LikeButton)는 몇 개든 같은 상태를 나눠 쓴다
 * (글 아래 반응 줄 · 모바일 하단 바). 글이 바뀌면 부르는 쪽이 key 로 새로 만든다.
 * 누르면 바로 바뀌어 보이고, 요청은 한 번에 하나만 보낸다 — 요청 중에 또 누르면 마지막에 원하는 상태만 기억했다가
 * 끝난 뒤 맞춘다. 화면을 떠나도 그 마지막 요청은 끝까지 보낸다(떠난 뒤에는 화면 갱신 · 안내만 막는다).
 * 실패하면 서버가 마지막으로 알려 준 상태로 되돌린다.
 */
export function LikeScope({ target = 'post', postId, liked, count, onNotice, children }: Props) {
  const [view, setView] = useState({ liked, count });
  const [burst, setBurst] = useState(false);
  const server = useRef({ liked, likeCount: count }); // 서버가 마지막으로 알려 준 상태
  const want = useRef(liked); // 지금 사람이 바라는 상태
  const sending = useRef(false);
  const mounted = useRef(true);
  const burstTimer = useRef<number | undefined>(undefined);
  const notice = useRef(onNotice);
  notice.current = onNotice;

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      window.clearTimeout(burstTimer.current);
    };
  }, []);

  // 목록을 다시 받아 서버 값이 바뀌면 따라간다 — 요청 중이거나 아직 보낼 것이 남았으면(바라는 상태가 서버와 다르면) 건드리지 않는다 (#1119)
  useEffect(() => {
    if (sending.current || want.current !== server.current.liked) return;
    server.current = { liked, likeCount: count };
    want.current = liked;
    setView({ liked, count });
  }, [liked, count]);

  const flush = async () => {
    if (sending.current) return;
    sending.current = true;
    try {
      // 서버 상태가 바라는 것과 다르면 맞춘다 — 요청 중에 더 눌렀으면 끝난 뒤 한 번 더. 화면을 떠났어도 계속한다.
      while (server.current.liked !== want.current) {
        const res: LikeState = await (target === 'comment'
          ? want.current ? likeComment(postId) : unlikeComment(postId)
          : want.current ? likePost(postId) : unlikePost(postId));
        server.current = res;
        if (mounted.current && res.liked === want.current) setView({ liked: res.liked, count: res.likeCount }); // 아니면 더 눌렀다 — 보이는 값은 두고 이어서 맞춘다
      }
    } catch (e) {
      want.current = server.current.liked;
      if (mounted.current) {
        setView({ liked: server.current.liked, count: server.current.likeCount });
        notice.current?.((e as Error).message || '공감하지 못했어요');
      }
    } finally {
      sending.current = false;
    }
  };

  const toggle = () => {
    want.current = !want.current;
    setView((v) => ({ liked: want.current, count: Math.max(0, v.count + (want.current ? 1 : -1)) }));
    if (want.current) {
      setBurst(true);
      window.clearTimeout(burstTimer.current);
      burstTimer.current = window.setTimeout(() => setBurst(false), 600);
    }
    void flush();
  };

  return <LikeContext.Provider value={{ ...view, burst, toggle }}>{children}</LikeContext.Provider>;
}

export function useLike(): LikeValue {
  const v = useContext(LikeContext);
  if (!v) throw new Error('LikeButton 은 LikeScope 안에서 쓴다');
  return v;
}
