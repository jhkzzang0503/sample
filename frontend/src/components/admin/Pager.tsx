import { cn } from '@/lib/utils';
import { pageItems } from '@/lib/text';

const pg = 'inline-flex h-11 min-w-11 items-center justify-center rounded-xl px-2';

/** 쪽 넘기기 — 글 목록과 같은 모양. 한 쪽뿐이면 보이지 않는다. */
export function Pager({ page, totalPages, go }: { page: number; totalPages: number; go: (p: number) => void }) {
  if (totalPages <= 1) return null;
  return (
    <nav aria-label="쪽" className="flex flex-wrap items-center justify-center gap-1.5 text-sm">
      <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page === 0} onClick={() => go(page - 1)}>
        이전
      </button>
      {pageItems(page, totalPages).map((it, i) =>
        it === '…' ? (
          <span key={`gap${i}`} className="px-1 text-ink-mute">
            …
          </span>
        ) : (
          <button
            key={it}
            type="button"
            className={cn(pg, it === page ? 'pointer-events-none bg-ink font-extrabold text-on-ink' : 'bg-surface/70')}
            aria-current={it === page ? 'page' : undefined}
            onClick={() => go(it)}
          >
            {it + 1}
          </button>
        ),
      )}
      <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page >= totalPages - 1} onClick={() => go(page + 1)}>
        다음
      </button>
    </nav>
  );
}
