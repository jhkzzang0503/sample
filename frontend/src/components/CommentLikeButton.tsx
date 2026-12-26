import { useEffect, useRef, useState } from 'react';
import { Heart } from 'lucide-react';
import { CommentLikeState, TimeoutError, likeComment, unlikeComment } from '@/api';
import { cn } from '@/lib/utils';

type Props = {
  commentId: number;
  /** 목록이 알려 준 상태 — 다시 받은 목록의 값은 보낼 것이 없을 때만 따라간다 */
  liked: boolean;
  count: number;
  /** 이 값을 받은 목록(새 목록이 올 때마다 달라진다) — 값이 전과 같아도 새 목록이 오면 서버 값을 다시 따라간다 */
  source: unknown;
  /** 안내 한 줄 (실패했을 때) */
  onNotice?: (text: string) => void;
  /** 누르거나 서버 응답이 올 때 부른다 — 응답이면 서버가 알려 준 상태. 늦게 온 목록이 이 값을 덮지 않게 부르는 쪽이 기억한다. */
  onTouch?: (commentId: number, confirmed?: CommentLikeState) => void;
  /** 시간 안에 응답이 없었다 — 반영됐는지 모르니 부르는 쪽이 목록을 다시 받아 맞춘다 (#1243) */
  onTimeout?: () => void;
};

/**
 * 댓글 공감 단추 (#1119) — 시안: 테두리 없는 하트와 숫자. 글 공감(#1116)과 같은 규칙으로 따로 둔다.
 * 누르면 바로 바뀌어 보이고, 요청은 한 번에 하나만 보낸다 — 요청 중에 또 누르면 마지막에 원하는 상태만 기억했다가 끝난 뒤 맞춘다.
 * 화면을 떠나도 그 마지막 요청은 끝까지 보낸다(떠난 뒤에는 화면 갱신 · 안내만 막는다). 실패하면 서버가 마지막으로 알려 준 상태로 되돌린다.
 */
export function CommentLikeButton({ commentId, liked, count, source, onNotice, onTouch, onTimeout }: Props) {
  const [view, setView] = useState({ liked, count });
  const [burst, setBurst] = useState(false);
  const server = useRef({ liked, likeCount: count }); // 서버가 마지막으로 알려 준 상태
  const want = useRef(liked); // 지금 사람이 바라는 상태
  const sending = useRef(false);
  const mounted = useRef(true);
  const burstTimer = useRef<number | undefined>(undefined);
  const notice = useRef(onNotice);
  notice.current = onNotice;
  const touch = useRef(onTouch);
  touch.current = onTouch;
  const timeout = useRef(onTimeout);
  timeout.current = onTimeout;

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      window.clearTimeout(burstTimer.current);
    };
  }, []);

  // 목록을 다시 받아 값이 바뀌면 따라간다 — 요청 중이거나 아직 보낼 것이 남았으면 건드리지 않는다
  useEffect(() => {
    if (sending.current || want.current !== server.current.liked) return;
    server.current = { liked, likeCount: count };
    want.current = liked; // 바라는 상태도 서버 값에 맞춘다 — 안 그러면 다음 누름이 서버 값과 같은 쪽으로 계산돼 요청이 나가지 않는다
    setView({ liked, count });
  }, [liked, count, source]);

  const flush = async () => {
    if (sending.current) return;
    sending.current = true;
    try {
      while (server.current.liked !== want.current) {
        const res = await (want.current ? likeComment(commentId) : unlikeComment(commentId));
        server.current = res;
        touch.current?.(commentId, res);
        if (mounted.current && res.liked === want.current) setView({ liked: res.liked, count: res.likeCount }); // 아니면 더 눌렀다 — 보이는 값은 두고 이어서 맞춘다
      }
    } catch (e) {
      want.current = server.current.liked;
      if (mounted.current) {
        setView({ liked: server.current.liked, count: server.current.likeCount });
        notice.current?.((e as Error).message || '공감하지 못했어요');
      }
      if (e instanceof TimeoutError) timeout.current?.(); // 서버에 반영됐는지 모른다 — 지금 상태를 다시 읽어 맞춘다
    } finally {
      sending.current = false;
    }
  };

  const toggle = () => {
    want.current = !want.current;
    touch.current?.(commentId);
    setView((v) => ({ liked: want.current, count: Math.max(0, v.count + (want.current ? 1 : -1)) }));
    if (want.current) {
      setBurst(true);
      window.clearTimeout(burstTimer.current);
      burstTimer.current = window.setTimeout(() => setBurst(false), 600);
    }
    void flush();
  };

  return (
    <button
      type="button"
      onClick={toggle}
      aria-pressed={view.liked}
      aria-label={`공감 ${view.count.toLocaleString('ko-KR')}`}
      className={cn('inline-flex h-9 items-center gap-[5px] rounded-[10px] px-2.5 text-[13px] font-bold hover:bg-ink/5', view.liked ? 'text-[#e5304a]' : 'text-ink-sub')}
    >
      <Heart size={16} strokeWidth={2.2} aria-hidden="true" className={burst ? 'burst' : ''} stroke="#f04452" fill={view.liked ? '#f04452' : 'none'} />
      <span aria-hidden="true">{view.count.toLocaleString('ko-KR')}</span>
    </button>
  );
}
