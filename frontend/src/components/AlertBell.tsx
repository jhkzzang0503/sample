import { Link, useLocation } from 'react-router-dom';
import { Bell } from 'lucide-react';
import { alertsName, countLabel, useAlerts } from '@/lib/alerts';
import { cn } from '@/lib/utils';

/** 빨간 개수 표시 — 0 이면 없다. 자리를 차지하지 않게 겹쳐 띄운다(놓을 곳은 className). 읽어 주는 이름은 감싸는 쪽이 정한다. */
export function CountBadge({ n, className }: { n: number; className: string }) {
  if (n <= 0) return null;
  return (
    <span
      aria-hidden="true"
      className={cn(
        'absolute box-border inline-flex h-[18px] min-w-[18px] items-center justify-center rounded-[9px] bg-[#f04452] px-1 text-[11px] font-bold leading-none text-white',
        className,
      )}
    >
      {countLabel(n)}
    </span>
  );
}

/** 머리의 알림 종 + 안 읽은 개수 (#1120 · 시안의 머리). 눌러서 알림 화면으로 간다. */
export function AlertBell() {
  const { unread } = useAlerts();
  const here = useLocation().pathname === '/alerts';
  return (
    <Link
      to="/alerts"
      aria-label={alertsName(unread)}
      aria-current={here ? 'page' : undefined}
      className={cn(
        'relative inline-flex size-11 shrink-0 items-center justify-center rounded-[14px] text-ink-sub transition-colors',
        here ? 'bg-raised text-ink shadow-sm' : 'bg-ink/5 hover:bg-surface/80',
      )}
    >
      <Bell size={20} strokeWidth={2.2} aria-hidden="true" />
      <CountBadge n={unread} className="right-1.5 top-1.5" />
    </Link>
  );
}
