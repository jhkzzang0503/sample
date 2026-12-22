import { NavLink, Outlet } from 'react-router-dom';
import { Bell, FileText, Home, MessageCircle, PenLine, User } from 'lucide-react';
import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';

type Item = { label: string; icon: ReactNode; to?: string; end?: boolean };

// to 가 없는 것은 아직 못 쓰는 자리(F2 · F12 등) — 비활성으로 보인다.
const MENU: Item[] = [
  { label: '홈', icon: <Home size={18} /> },
  { label: '게시판', icon: <FileText size={18} />, to: '/', end: true },
  { label: '글쓰기', icon: <PenLine size={18} />, to: '/write' },
  { label: '알림', icon: <Bell size={18} /> },
  { label: '내 정보', icon: <User size={18} /> },
];

const base = 'inline-flex items-center gap-2 rounded-xl px-3.5 h-10 text-[15px] whitespace-nowrap';

function MenuItem({ item, className }: { item: Item; className?: string }) {
  if (!item.to) {
    return (
      <span aria-disabled="true" title="준비 중" className={cn(base, 'cursor-not-allowed text-ink-mute/70', className)}>
        {item.icon}
        {item.label}
      </span>
    );
  }
  return (
    <NavLink
      to={item.to}
      end={item.end}
      className={({ isActive }) =>
        cn(base, className, isActive ? 'bg-white font-extrabold text-ink shadow-sm' : 'text-ink-sub hover:bg-white/70')
      }
    >
      {item.icon}
      {item.label}
    </NavLink>
  );
}

/** 공통 틀 — 머리 · 왼쪽 메뉴(900px 이상) · 본문. 좁으면 메뉴가 머리 아래 한 줄로 옮겨 간다 (#1070). */
export function Layout() {
  return (
    <div className="min-h-screen">
      <header className="sticky top-0 z-10 border-b border-line bg-white/80 backdrop-blur">
        <div className="mx-auto flex max-w-[1180px] items-center gap-3 px-4 py-3 fold:px-6">
          <NavLink to="/" className="flex items-center gap-2.5 text-xl font-black tracking-tight">
            <span className="inline-flex size-9 items-center justify-center rounded-xl bg-accent text-white">
              <MessageCircle size={20} />
            </span>
            게시판
          </NavLink>
          <span
            aria-disabled="true"
            title="로그인은 준비 중"
            className="ml-auto inline-flex size-10 items-center justify-center rounded-full bg-accent-soft text-ink-mute"
          >
            <User size={18} />
          </span>
        </div>
        <nav aria-label="메뉴" className="mx-auto flex max-w-[1180px] gap-1 overflow-x-auto px-4 pb-2 md:hidden">
          {MENU.map((it) => (
            <MenuItem key={it.label} item={it} />
          ))}
        </nav>
      </header>

      <div className="mx-auto flex max-w-[1180px] gap-6 px-4 py-6 fold:px-6">
        <nav aria-label="왼쪽 메뉴" className="hidden w-[200px] shrink-0 flex-col gap-1 md:flex fold2:w-[220px]">
          {MENU.map((it) => (
            <MenuItem key={it.label} item={it} />
          ))}
        </nav>
        <main className="min-w-0 flex-1">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
