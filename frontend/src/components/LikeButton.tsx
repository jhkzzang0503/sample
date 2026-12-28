import { ReactionKind } from '@/api';
import { useLike } from '@/components/LikeScope';
import { cn } from '@/lib/utils';

type Props = {
  kind: ReactionKind;
  /** 크게(글 아래 반응 줄) · 작게(모바일 하단 바 — 시안: 테두리 없이 하트와 숫자, 공감 전용) · card(홈 글 카드 — 시안: 안 눌렸을 땐 바탕 없이 하트와 숫자, #1122) */
  size?: 'lg' | 'md' | 'card';
};

/**
 * 시안(Post.dc.html)의 세 반응 — 이름 · 색 · 눌렀을 때 배경 · 아이콘 path(시안 그대로). 하트만 눌리면 속이 찬다.
 * text 는 큰 단추(반응 줄)의 눌린 글자색, barText 는 하단 바 공감의 눌린 글자색 — 시안이 두 곳을 다르게 둔다.
 */
const KINDS: Record<ReactionKind, { label: string; color: string; soft: string; text: string; barText: string; fillOn: boolean; d: string }> = {
  LIKE: {
    label: '공감',
    color: '#f04452',
    soft: 'rgba(240,68,82,0.1)',
    text: 'var(--reaction-like-text)',
    barText: 'var(--reaction-like-bar)',
    fillOn: true,
    d: 'M12 20s-7-4.4-9-8.6C1.6 8.3 3.6 5 7 5c2 0 3.6 1 5 2.6C13.4 6 15 5 17 5c3.4 0 5.4 3.3 4 6.4C19 15.6 12 20 12 20z',
  },
  HELPFUL: {
    label: '도움돼요',
    color: '#00a372',
    soft: 'rgba(0,163,114,0.1)',
    text: 'var(--reaction-helpful-text)',
    barText: 'var(--reaction-helpful-text)',
    fillOn: false,
    d: 'M7 11v9H4v-9zM7 11l4-8c1.7 0 3 1.3 3 3v3h5a2 2 0 0 1 2 2.3l-1.2 7A2 2 0 0 1 17.8 20H7',
  },
  FUNNY: {
    label: '재밌어요',
    color: '#f2711c',
    soft: 'rgba(242,113,28,0.1)',
    text: 'var(--reaction-funny-text)',
    barText: 'var(--reaction-funny-text)',
    fillOn: false,
    d: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM8 14s1.5 2.5 4 2.5 4-2.5 4-2.5M9 9.5h.01M15 9.5h.01',
  },
};

/** 반응 단추 (#1116 · #1121) — 상태와 요청은 LikeScope 가 갖는다. 한 화면에 몇 개를 놓아도 같은 상태를 보인다. */
export function LikeButton({ kind, size = 'lg' }: Props) {
  const { my, counts, burst, toggle } = useLike();
  const k = KINDS[kind];
  const on = my === kind;
  const count = counts[kind];
  const big = size === 'lg';
  const card = size === 'card';
  return (
    <button
      type="button"
      onClick={() => toggle(kind)}
      aria-pressed={on}
      aria-label={`${k.label} ${count.toLocaleString('ko-KR')}`}
      style={on ? { borderColor: big ? k.color : undefined, backgroundColor: k.soft, color: big ? k.text : k.barText } : undefined}
      className={
        big
          ? // 휴대폰에서는 셋이 한 줄에 같은 폭으로 — 위에 아이콘 · 수, 아래에 이름 (#1457)
            `inline-flex h-[52px] items-center gap-2 rounded-[18px] border-[1.5px] px-5 text-[15px] font-extrabold transition-all duration-200 max-xs:grid max-xs:h-14 max-xs:min-w-0 max-xs:grid-cols-[auto_auto] max-xs:content-center max-xs:justify-center max-xs:gap-x-1 max-xs:gap-y-0 max-xs:px-0.5 max-xs:text-sm ${
              on ? '' : 'border-ink/10 bg-surface text-ink-body'
            }`
          : card
            ? `inline-flex h-11 items-center gap-1.5 rounded-xl border-0 px-3 text-sm font-extrabold transition-colors duration-200 ${on ? '' : 'bg-transparent text-ink-sub'}`
            : `inline-flex h-12 items-center gap-1.5 rounded-[14px] border-0 px-3.5 font-extrabold ${on ? '' : 'bg-ink/5 text-ink-body'}`
      }
    >
      <svg
        aria-hidden="true"
        width={big ? 22 : card ? 19 : 20}
        height={big ? 22 : card ? 19 : 20}
        viewBox="0 0 24 24"
        fill={on && k.fillOn ? k.color : 'none'}
        stroke={k.color}
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
        className={cn(burst === kind && 'burst', big && 'max-xs:size-[18px]')}
      >
        <path d={k.d} />
      </svg>
      {big ? (
        <span aria-hidden="true" className="max-xs:contents">
          <span className={cn('max-xs:col-span-2 max-xs:row-start-2 max-xs:text-xs max-xs:font-bold max-xs:leading-4', !on && 'max-xs:text-ink-mute')}>{k.label} </span>
          <span className="max-xs:col-start-2 max-xs:row-start-1">{count.toLocaleString('ko-KR')}</span>
        </span>
      ) : (
        <span aria-hidden="true">{count.toLocaleString('ko-KR')}</span>
      )}
    </button>
  );
}
