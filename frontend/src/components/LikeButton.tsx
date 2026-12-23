import { Heart } from 'lucide-react';
import { useLike } from '@/components/LikeScope';

type Props = {
  /** 크게(글 아래 반응 줄) · 작게(모바일 하단 바 — 시안: 테두리 없이 하트와 숫자) */
  size?: 'lg' | 'md';
};

/** 공감 단추 (#1116) — 상태와 요청은 LikeScope 가 갖는다. 한 화면에 몇 개를 놓아도 같은 상태를 보인다. */
export function LikeButton({ size = 'lg' }: Props) {
  const { liked, count, burst, toggle } = useLike();
  const big = size === 'lg';
  return (
    <button
      type="button"
      onClick={toggle}
      aria-pressed={liked}
      aria-label={`공감 ${count.toLocaleString('ko-KR')}`}
      className={
        big
          ? `inline-flex h-[52px] items-center gap-2 rounded-[18px] border-[1.5px] px-5 text-[15px] font-extrabold transition-all duration-200 ${
              liked ? 'border-[#f04452] bg-[rgba(240,68,82,0.1)] text-[#e5304a]' : 'border-ink/10 bg-white text-[#333d4b]'
            }`
          : `inline-flex h-12 items-center gap-1.5 rounded-[14px] border-0 px-3.5 font-extrabold ${
              liked ? 'bg-[rgba(240,68,82,0.1)] text-[#e5304a]' : 'bg-ink/5 text-[#333d4b]'
            }`
      }
    >
      <Heart size={big ? 22 : 20} strokeWidth={2} aria-hidden="true" className={burst ? 'burst' : ''} stroke="#f04452" fill={liked ? '#f04452' : 'none'} />
      <span aria-hidden="true">{big ? '공감 ' : ''}{count.toLocaleString('ko-KR')}</span>
    </button>
  );
}
