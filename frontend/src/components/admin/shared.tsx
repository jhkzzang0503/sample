import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';

// 표 — 휴대폰(560px 미만)에서는 줄마다 카드로 쌓아 처리 단추가 화면 밖에 있지 않게 한다 (#1128). 넓은 화면은 시안의 표 그대로.
export const tableCls = 'w-full border-separate border-spacing-0 text-[15px] xs:min-w-[720px] max-xs:block';
export const theadCls = 'max-xs:sr-only';
export const th = 'bg-ink/[0.03] px-4 py-3.5 text-left text-[13px] font-bold text-ink-sub';
export const rowCls = 'group row max-xs:block max-xs:border-b max-xs:border-ink/[0.07] max-xs:px-4 max-xs:py-3 max-xs:last:border-b-0';
export const td = 'border-b border-ink/[0.07] px-4 py-3.5 align-middle group-last:border-b-0 max-xs:block max-xs:border-b-0 max-xs:px-0 max-xs:py-1.5';
export const act = 'h-11 whitespace-nowrap rounded-xl border-[1.5px] border-ink/[0.12] bg-surface px-3.5 text-sm font-bold hover:bg-accent-soft disabled:opacity-50';
// 휴대폰의 줄 안 단추 — 보이는 높이는 32px, 누르는 곳은 위아래로 넓혀 44px 이상 (#1457)
export const rowAct = cn(act, 'max-xs:relative max-xs:h-8 max-xs:px-2.5 max-xs:after:absolute max-xs:after:inset-x-0 max-xs:after:-inset-y-2');
// 휴대폰의 회원 · 게시판 카드 — 첫 줄 이름과 상태, 둘째 줄 수, 단추는 오른쪽 (#1457)
export const nameRow = cn(rowCls, 'max-xs:grid max-xs:grid-cols-[minmax(0,max-content)_auto_1fr_auto] max-xs:items-center max-xs:gap-x-1.5 max-xs:gap-y-0.5 max-xs:px-3');
export const nameCell = 'max-xs:col-start-1 max-xs:row-start-1 max-xs:min-w-0 max-xs:p-0';
export const countCell = 'max-xs:whitespace-nowrap max-xs:col-span-3 max-xs:col-start-1 max-xs:row-start-2 max-xs:p-0 max-xs:text-[13px] max-xs:text-ink-sub';
export const stateCell = 'max-xs:col-start-2 max-xs:row-start-1 max-xs:p-0';
export const actCell = 'max-xs:col-start-4 max-xs:row-span-2 max-xs:row-start-1 max-xs:p-0';
export const wrap = 'overflow-x-auto rounded-[18px] border border-ink/[0.07] bg-surface';

const CHIP: Record<string, string> = {
  WAIT: 'bg-[#fff4d6] text-[#8a5a00]',
  HIDE: 'bg-[#ffeef0] text-[#b4232f]',
  PASS: 'bg-[#e5fbf1] text-[#0b7a54]',
  ON: 'bg-[#e5fbf1] text-[#0b7a54]',
  OFF: 'bg-ink/[0.07] text-ink-sub',
};

export function Chip({ tone, children }: { tone: string; children: ReactNode }) {
  return <span className={cn('inline-block whitespace-nowrap rounded-[9px] px-2.5 py-1 text-[13px] font-extrabold max-xs:px-2', CHIP[tone])}>{children}</span>;
}

export const Loading = () => <p className="text-sm text-ink-mute">불러오는 중…</p>;

export function LoadError({ message, retry }: { message: string; retry: () => void }) {
  return (
    <div className="flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
      <span className="min-w-0 flex-1 break-words">{message}</span>
      <Button variant="outline" size="sm" onClick={retry}>
        다시 시도
      </Button>
    </div>
  );
}
