import { Link } from 'react-router-dom';
import type { Board } from '@/api';
import { cn } from '@/lib/utils';

/** 게시판을 오가는 탭 — 시안의 게시판 줄. 고른 게시판은 주소(?board=)에 있다 (#1113). null 은 「전체」. */
export function BoardTabs({ boards, current }: { boards: Board[]; current: number | null }) {
  const item = (to: string, label: string, active: boolean) => (
    <Link
      key={label}
      to={to}
      aria-current={active ? 'page' : undefined}
      className={cn(
        'inline-flex h-10 shrink-0 items-center rounded-xl px-3.5 text-[15px]',
        active ? 'bg-raised font-extrabold text-ink shadow-sm' : 'text-ink-sub hover:bg-surface/70',
      )}
    >
      {label}
    </Link>
  );
  return (
    <nav aria-label="게시판" className="mb-4 flex gap-1 overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
      {item('/boards', '전체', current === null)}
      {boards.map((b) => item(`/boards?board=${b.id}`, b.name, current === b.id))}
    </nav>
  );
}
