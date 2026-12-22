import { cn } from '@/lib/utils';

// 같은 이름은 늘 같은 색 — 이름 글자에서 번호를 만든다.
const COLORS = [
  'bg-amber-100 text-amber-800',
  'bg-sky-100 text-sky-800',
  'bg-emerald-100 text-emerald-800',
  'bg-rose-100 text-rose-800',
  'bg-violet-100 text-violet-800',
  'bg-orange-100 text-orange-800',
];

export function colorOf(name: string) {
  let h = 0;
  for (const ch of Array.from(name)) h = (h * 31 + (ch.codePointAt(0) ?? 0)) >>> 0;
  return COLORS[h % COLORS.length];
}

export function Avatar({ name, className }: { name: string; className?: string }) {
  const first = Array.from(name.trim())[0] ?? '?';
  return (
    <span
      aria-hidden="true"
      className={cn('inline-flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-extrabold', colorOf(name), className)}
    >
      {first}
    </span>
  );
}
