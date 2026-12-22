import type { ReactNode } from 'react';

export function PageTitle({ title, sub, action }: { title: string; sub?: ReactNode; action?: ReactNode }) {
  return (
    <div className="mb-4 flex flex-wrap items-end justify-between gap-3">
      <div className="min-w-0">
        <h1 className="text-2xl font-black tracking-tight">{title}</h1>
        {sub && <p className="mt-1 text-sm text-ink-mute">{sub}</p>}
      </div>
      {action}
    </div>
  );
}
