import { useEffect } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { Search } from 'lucide-react';
import { cn } from '@/lib/utils';

/** 글 쓰는 칸 · 입력 칸에 있을 때는 Ctrl K 를 가로채지 않는다. */
const typing = (t: EventTarget | null) => t instanceof HTMLElement && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName));
/** 쓰던 글이 사라질 수 있는 화면 — 글쓰기 · 고치기 */
const writing = (path: string) => path === '/write' || /^\/posts\/[^/]+\/edit$/.test(path);
/** 열린 대화 상자가 있으면 그 뒤 화면으로 가지 않는다 */
const dialogOpen = () => document.querySelector('[role="dialog"], [role="alertdialog"], dialog[open]') !== null;

/** 홈(`/`)에서 940px 이상일 때만 보이는 넓은 검색 칸 (#1124 · 시안 홈의 머리). 누르면 검색 화면으로 간다. */
export function HeaderSearchBox() {
  if (useLocation().pathname !== '/') return null;
  return (
    <Link
      to="/search"
      aria-label="글, 사람을 찾아보세요 Ctrl K 검색"
      className="mx-auto hidden h-11 max-w-[520px] flex-1 items-center gap-2.5 rounded-[14px] border border-ink/[0.08] bg-ink/[0.045] px-4 text-[15px] text-ink-mute fold:flex"
    >
      <Search size={18} strokeWidth={2.2} aria-hidden="true" />
      <span className="min-w-0 flex-1 truncate">글, 사람을 찾아보세요</span>
      <span aria-hidden="true" className="whitespace-nowrap rounded-md border border-ink/[0.08] px-1.5 py-px text-xs">
        Ctrl K
      </span>
    </Link>
  );
}

/**
 * 머리 오른쪽 묶음의 돋보기 단추 — 알림 종 바로 왼쪽 (#1124 · 시안). 검색 화면에서는 흰 바탕, 홈 940px 이상에서는 넓은 칸이 대신한다.
 * Ctrl K 로도 검색 화면으로 간다 — 입력 칸 · 글쓰기 · 고치기 화면 · 열린 대화 상자가 있을 때는 움직이지 않는다.
 */
export function SearchButton() {
  const { pathname } = useLocation();
  const navigate = useNavigate();
  const here = pathname === '/search';

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (!(e.ctrlKey || e.metaKey) || e.shiftKey || e.altKey || e.key.toLowerCase() !== 'k') return;
      if (typing(e.target) || here || writing(pathname) || dialogOpen()) return;
      e.preventDefault();
      navigate('/search');
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [here, pathname, navigate]);

  return (
    <Link
      to="/search"
      aria-label="검색"
      aria-current={here ? 'page' : undefined}
      className={cn(
        'relative inline-flex size-11 shrink-0 items-center justify-center rounded-[14px] text-ink-sub transition-colors',
        here ? 'bg-raised text-ink shadow-sm' : 'bg-surface/70 hover:bg-surface/90',
        pathname === '/' && 'fold:hidden',
      )}
    >
      <Search size={20} strokeWidth={2.2} aria-hidden="true" />
    </Link>
  );
}
