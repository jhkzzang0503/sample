import { Link, useLocation } from 'react-router-dom';
import { Bell } from 'lucide-react';
import { countLabel, useAlerts } from '@/lib/alerts';
import { cn } from '@/lib/utils';

/** 머리의 알림 종 + 안 읽은 개수 (#1120 · 시안의 머리). 눌러서 알림 화면으로 간다. */
export function AlertBell() {
  const { unread } = useAlerts();
  const here = useLocation().pathname === '/alerts';
  const label = unread > 0 ? `알림 ${unread > 99 ? '99개 이상' : `${unread}개`}` : '알림';
  return (
    <Link
      to="/alerts"
      aria-label={label}
      aria-current={here ? 'page' : undefined}
      className={cn(
        'relative inline-flex size-11 shrink-0 items-center justify-center rounded-[14px] text-ink-sub transition-colors',
        here ? 'bg-raised text-ink shadow-sm' : 'bg-ink/5 hover:bg-surface/80',
      )}
    >
      <Bell size={20} strokeWidth={2.2} aria-hidden="true" />
      {unread > 0 && (
        <span
          aria-hidden="true"
          className="absolute right-1.5 top-1.5 box-border inline-flex h-[18px] min-w-[18px] items-center justify-center rounded-[9px] bg-[#f04452] px-1 text-[11px] font-bold leading-none text-white"
        >
          {countLabel(unread)}
        </span>
      )}
    </Link>
  );
}
