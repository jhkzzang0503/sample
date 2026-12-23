import { useEffect, useState } from 'react';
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

/** photo 가 있으면 프로필 사진, 없거나 못 불러오면 닉네임 첫 글자 (#1118). */
export function Avatar({ name, className, photo }: { name: string; className?: string; photo?: string | null }) {
  const first = Array.from(name.trim())[0] ?? '?';
  const [broken, setBroken] = useState(false);
  useEffect(() => setBroken(false), [photo]);
  if (photo && !broken) {
    return (
      <img
        src={photo}
        alt=""
        aria-hidden="true"
        onError={() => setBroken(true)}
        className={cn('inline-block size-6 shrink-0 rounded-full bg-ink/5 object-cover', className)}
      />
    );
  }
  return (
    <span
      aria-hidden="true"
      className={cn('inline-flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-extrabold', colorOf(name), className)}
    >
      {first}
    </span>
  );
}
