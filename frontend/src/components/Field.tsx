import type { ComponentProps, ReactNode } from 'react';
import { Check } from 'lucide-react';
import { cn } from '@/lib/utils';
import { Input } from '@/components/ui/input';

/** 라벨 + 입력 + 칸 옆 안내(오류는 빨강 · 통과는 초록 · 힌트는 회색). leading 은 칸 앞 아이콘 · valid 는 통과한 칸(끝에 맞음 표시 · okText 가 있으면 초록 안내) · invalid 는 안내 글 없이 빨간 테두리만 (#1159). */
export function Field({
  id,
  label,
  error,
  hint,
  okText,
  valid,
  invalid,
  leading,
  trailing,
  ...input
}: {
  label: string;
  error?: string;
  hint?: string;
  okText?: string;
  valid?: boolean;
  invalid?: boolean;
  leading?: ReactNode;
  trailing?: ReactNode;
} & Omit<ComponentProps<'input'>, 'className'> & { id: string }) {
  const msgId = `${id}-msg`;
  const ok = !error && !!valid && !!okText;
  const showCheck = !!valid && !error && !invalid && !trailing;
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={id} className="text-sm font-bold">
        {label}
      </label>
      <div className="relative">
        {leading && (
          <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 left-4 flex items-center text-ink-mute">
            {leading}
          </span>
        )}
        <Input
          id={id}
          aria-invalid={error || invalid ? true : undefined}
          aria-describedby={msgId}
          className={cn(
            'h-[52px] rounded-2xl border-[1.5px] px-4 text-base',
            leading && 'pl-11',
            (trailing || showCheck) && 'pr-12',
            (error || invalid) && 'border-[#f04452]',
          )}
          {...input}
        />
        {showCheck && (
          <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-4 flex items-center text-[#00885f]">
            <Check size={20} strokeWidth={2.8} />
          </span>
        )}
        {trailing && <div className="absolute inset-y-0 right-1.5 flex items-center">{trailing}</div>}
      </div>
      <span id={msgId} aria-live="polite" className={cn('min-h-[18px] text-[13px]', error ? 'text-[#b4232f]' : ok ? 'text-[#00704f]' : 'text-ink-mute')}>
        {error || (ok ? okText : hint) || ''}
      </span>
    </div>
  );
}
