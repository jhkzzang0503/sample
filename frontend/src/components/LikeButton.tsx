import { Heart, Smile, ThumbsUp } from 'lucide-react';
import { ReactionKind } from '@/api';
import { useLike } from '@/components/LikeScope';

type Props = {
  kind: ReactionKind;
  /** 크게(글 아래 반응 줄) · 작게(모바일 하단 바 — 시안: 테두리 없이 하트와 숫자, 공감 전용) */
  size?: 'lg' | 'md';
};

/** 시안의 세 반응 — 이름 · 색 · 눌렀을 때 배경 · 하트만 눌리면 속이 찬다 */
const KINDS: Record<ReactionKind, { label: string; color: string; soft: string; text: string; fillOn: boolean }> = {
  LIKE: { label: '공감', color: '#f04452', soft: 'rgba(240,68,82,0.1)', text: '#e5304a', fillOn: true },
  HELPFUL: { label: '도움돼요', color: '#00a372', soft: 'rgba(0,163,114,0.1)', text: '#00a372', fillOn: false },
  FUNNY: { label: '재밌어요', color: '#f2711c', soft: 'rgba(242,113,28,0.1)', text: '#f2711c', fillOn: false },
};

/** 반응 단추 (#1116 · #1121) — 상태와 요청은 LikeScope 가 갖는다. 한 화면에 몇 개를 놓아도 같은 상태를 보인다. */
export function LikeButton({ kind, size = 'lg' }: Props) {
  const { my, counts, burst, toggle } = useLike();
  const k = KINDS[kind];
  const on = my === kind;
  const count = counts[kind];
  const big = size === 'lg';
  const Icon = kind === 'LIKE' ? Heart : kind === 'HELPFUL' ? ThumbsUp : Smile;
  return (
    <button
      type="button"
      onClick={() => toggle(kind)}
      aria-pressed={on}
      aria-label={`${k.label} ${count.toLocaleString('ko-KR')}`}
      style={on ? { borderColor: big ? k.color : undefined, backgroundColor: k.soft, color: k.text } : undefined}
      className={
        big
          ? `inline-flex h-[52px] items-center gap-2 rounded-[18px] border-[1.5px] px-5 text-[15px] font-extrabold transition-all duration-200 ${
              on ? '' : 'border-ink/10 bg-white text-[#333d4b]'
            }`
          : `inline-flex h-12 items-center gap-1.5 rounded-[14px] border-0 px-3.5 font-extrabold ${on ? '' : 'bg-ink/5 text-[#333d4b]'}`
      }
    >
      <Icon
        size={big ? 22 : 20}
        strokeWidth={2}
        aria-hidden="true"
        className={burst === kind ? 'burst' : ''}
        stroke={k.color}
        fill={on && k.fillOn ? k.color : 'none'}
      />
      <span aria-hidden="true">{big ? `${k.label} ` : ''}{count.toLocaleString('ko-KR')}</span>
    </button>
  );
}
