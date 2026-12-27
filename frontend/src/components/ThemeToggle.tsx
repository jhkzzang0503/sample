import { Moon, Sun } from 'lucide-react';
import { toggleTheme, useTheme } from '@/lib/theme';
import { cn } from '@/lib/utils';

/** 어두운 · 밝은 화면 바꾸기 — 확정 시안(홈) 머리글의 단추 (#1129) */
export function ThemeToggle({ className }: { className?: string }) {
  const dark = useTheme() === 'dark';
  return (
    <button
      type="button"
      onClick={toggleTheme}
      aria-label={dark ? '밝은 화면으로' : '어두운 화면으로'}
      className={cn('inline-flex size-11 shrink-0 items-center justify-center rounded-[14px] border border-line bg-ink/5 hover:bg-ink/10', className)}
    >
      {dark ? <Sun size={20} aria-hidden="true" className="text-[#ffd257]" /> : <Moon size={19} aria-hidden="true" className="text-ink-sub" />}
    </button>
  );
}
