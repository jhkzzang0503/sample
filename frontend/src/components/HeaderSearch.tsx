import { useEffect } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { Search } from 'lucide-react';
import { cn } from '@/lib/utils';

/** 글 쓰는 칸 · 입력 칸에 있을 때는 Ctrl K 를 가로채지 않는다. */
const typing = (t: EventTarget | null) => t instanceof HTMLElement && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName));

/**
 * 머리의 검색 자리 (#1124 · 시안). 홈(`/`)에서 940px 이상이면 넓은 검색 칸 — 누르거나 Ctrl K 로 검색 화면으로 간다.
 * 그 밖에는 돋보기 단추(검색 화면에서는 흰 바탕).
 */
export function HeaderSearch() {
  const { pathname } = useLocation();
  const navigate = useNavigate();
  const here = pathname === '/search';
  const home = pathname === '/';

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (!(e.ctrlKey || e.metaKey) || e.shiftKey || e.altKey || e.key.toLowerCase() !== 'k') return;
      if (typing(e.target) || here) return;
      e.preventDefault();
      navigate('/search');
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [here, navigate]);

  return (
    <>
      {home && (
        <Link
          to="/search"
          aria-label="검색"
          className="mx-auto hidden h-11 max-w-[520px] flex-1 items-center gap-2.5 rounded-[14px] border border-ink/[0.08] bg-ink/[0.045] px-4 text-[15px] text-ink-mute fold:flex"
        >
          <Search size={18} strokeWidth={2.2} aria-hidden="true" />
          <span className="min-w-0 flex-1 truncate">글, 사람을 찾아보세요</span>
          <span aria-hidden="true" className="whitespace-nowrap rounded-md border border-ink/[0.08] px-1.5 py-px text-xs">
            Ctrl K
          </span>
        </Link>
      )}
      <Link
        to="/search"
        aria-label="검색"
        aria-current={here ? 'page' : undefined}
        className={cn(
          'relative inline-flex size-11 shrink-0 items-center justify-center rounded-[14px] text-ink-sub transition-colors',
          here ? 'bg-white text-ink shadow-sm' : 'bg-white/70 hover:bg-white/90',
          home && 'fold:hidden',
        )}
      >
        <Search size={20} strokeWidth={2.2} aria-hidden="true" />
      </Link>
    </>
  );
}
