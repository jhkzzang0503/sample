import { useCallback, useEffect, useRef, useState } from 'react';
import { Lock } from 'lucide-react';
import { useAuth } from '@/lib/auth';
import { cn } from '@/lib/utils';
import { Notice } from '@/components/Notice';
import { Boards } from '@/components/admin/Boards';
import { Log } from '@/components/admin/Log';
import { Members } from '@/components/admin/Members';
import { Reports } from '@/components/admin/Reports';

// 시안의 탭 줄 — 신고 · 회원 · 게시판 · 처리 기록 (#1128 에서 모두 열렸다)
const TABS = ['신고', '회원', '게시판', '처리 기록'] as const;
type Tab = (typeof TABS)[number];

/** 관리자 화면 (#1114 · #1128) — 신고 처리 · 회원 이용 정지 · 게시판 · 처리 기록. 관리자만 열리고, 막는 것은 서버다(주소로 들어온 일반 회원은 안내만 본다). */
export default function AdminPage() {
  const { member } = useAuth();
  if (!member?.admin) {
    return <Notice title="관리자만 볼 수 있어요" detail="이 화면은 관리자에게만 열려 있어요." />;
  }
  return <Admin />;
}

function Admin() {
  const [tab, setTab] = useState<Tab>('신고');
  const [toast, setToast] = useState('');
  const timer = useRef<number>(undefined);
  useEffect(() => () => window.clearTimeout(timer.current), []);
  const say = useCallback((t: string) => {
    setToast(t);
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setToast(''), 2200);
  }, []);

  return (
    <div className="flex flex-col gap-4">
      {toast && (
        <div role="status" className="pop pointer-events-none fixed inset-x-0 bottom-[calc(2.25rem+var(--dock))] z-50 flex justify-center px-4">
          <span className="rounded-[14px] bg-toast/92 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,.25)]">{toast}</span>
        </div>
      )}
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-[28px] font-black tracking-tight">관리자</h1>
        <span className="inline-flex items-center gap-1.5 text-sm text-ink-sub">
          <Lock size={15} aria-hidden="true" />
          관리자에게만 보이는 화면이에요
        </span>
      </div>
      <div role="group" aria-label="관리 종류" className="flex">
        <div className="inline-flex flex-wrap gap-0.5 rounded-[14px] bg-ink/5 p-1">
          {TABS.map((t) => (
            <button
              key={t}
              type="button"
              aria-pressed={tab === t}
              onClick={() => setTab(t)}
              className={cn('h-11 rounded-[11px] px-4 text-sm', tab === t ? 'bg-raised font-extrabold shadow-sm' : 'text-ink-sub')}
            >
              {t}
            </button>
          ))}
        </div>
      </div>
      <section className="glass-card flex flex-col gap-4 px-[18px] py-6 xs:px-[26px]">
        {tab === '신고' && <Reports say={say} />}
        {tab === '회원' && <Members say={say} />}
        {tab === '게시판' && <Boards say={say} />}
        {tab === '처리 기록' && <Log />}
      </section>
    </div>
  );
}
