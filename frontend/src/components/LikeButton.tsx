import { useEffect, useRef, useState } from 'react';
import { Heart } from 'lucide-react';
import { likePost, unlikePost } from '@/api';

type Props = {
  postId: number;
  liked: boolean;
  count: number;
  /** 안내 한 줄 (실패했을 때) */
  onNotice?: (text: string) => void;
  /** 크게(글 아래 반응 줄) · 작게(모바일 하단 바 — #1117 이 쓴다) */
  size?: 'lg' | 'md';
};

/**
 * 공감 단추 (#1116) — 상태와 요청까지 이 안에 있다. 글이 바뀌면 부르는 쪽이 key 로 새로 만든다.
 * 누르면 바로 바뀌어 보이고(서버 답을 기다리지 않음), 요청은 한 번에 하나만 보낸다 —
 * 요청 중에 또 누르면 마지막에 원하는 상태만 기억했다가 끝난 뒤 한 번 더 맞춘다. 실패하면 서버가 알려 준 마지막 상태로 되돌린다.
 */
export function LikeButton({ postId, liked, count, onNotice, size = 'lg' }: Props) {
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
      mounted.current = false; // 화면을 떠난 뒤 늦게 온 답은 상태에 넣지 않는다
      window.clearTimeout(burstTimer.current);
    };
  }, []);

  const flush = async () => {
    if (sending.current) return;
    sending.current = true;
    try {
      // 서버 상태가 바라는 것과 다르면 맞춘다 — 요청 중에 더 눌렀으면 끝난 뒤 한 번 더
      while (mounted.current && server.current.liked !== want.current) {
        const res = await (want.current ? likePost(postId) : unlikePost(postId));
        server.current = res;
        if (!mounted.current) return;
        if (res.liked === want.current) setView({ liked: res.liked, count: res.likeCount }); // 아니면 더 눌렀다 — 보이는 값은 두고 이어서 맞춘다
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

  const big = size === 'lg';
  return (
    <button
      type="button"
      onClick={toggle}
      aria-pressed={view.liked}
      aria-label="공감"
      className={`inline-flex items-center gap-2 border-[1.5px] font-extrabold transition-all duration-200 ${
        big ? 'h-[52px] rounded-[18px] px-5 text-[15px]' : 'h-12 rounded-[14px] px-3.5'
      } ${view.liked ? 'border-[#f04452] bg-[rgba(240,68,82,0.1)] text-[#e5304a]' : 'border-ink/10 bg-white text-[#333d4b]'}`}
    >
      <Heart
        size={big ? 22 : 20}
        strokeWidth={2}
        aria-hidden="true"
        className={burst ? 'burst' : ''}
        stroke="#f04452"
        fill={view.liked ? '#f04452' : 'none'}
      />
      공감 {view.count.toLocaleString('ko-KR')}
    </button>
  );
}
