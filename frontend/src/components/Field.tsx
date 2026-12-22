import type { ComponentProps, ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { Input } from '@/components/ui/input';

/** 라벨 + 입력 + 칸 옆 안내(오류는 빨강 · 통과는 초록 · 힌트는 회색). */
export function Field({
  id,
  label,
  error,
  hint,
  trailing,
  ...input
}: { label: string; error?: string; hint?: string; trailing?: ReactNode } & Omit<ComponentProps<'input'>, 'className'> & { id: string }) {
  const msgId = `${id}-msg`;
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={id} className="text-sm font-bold">
        {label}
      </label>
      <div className="relative">
        <Input
          id={id}
          aria-invalid={error ? true : undefined}
          aria-describedby={msgId}
          className={cn('h-[52px] rounded-2xl border-[1.5px] px-4 text-base', trailing && 'pr-12', error && 'border-[#f04452]')}
          {...input}
        />
        {trailing && <div className="absolute inset-y-0 right-1.5 flex items-center">{trailing}</div>}
      </div>
      <span id={msgId} aria-live="polite" className={cn('min-h-[18px] text-[13px]', error ? 'text-[#b4232f]' : 'text-ink-mute')}>
        {error || hint || ''}
      </span>
    </div>
  );
}
