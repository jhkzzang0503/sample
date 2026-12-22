import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { MessageCircle } from 'lucide-react';

/** 로그인 · 가입 화면의 틀 — 시안의 둘로 나뉜 모양(왼쪽 소개 · 오른쪽 폼). 1000px 아래에서는 소개가 위로 올라온다 (#1071). */
export function AuthShell({ children }: { children: ReactNode }) {
  return (
    <div className="flex min-h-screen flex-col bg-page fold2:flex-row">
      <section className="relative flex flex-col gap-8 overflow-hidden bg-[#13103a] px-6 py-7 text-white fold2:flex-1 fold2:justify-between fold2:px-14 fold2:py-12">
        <div aria-hidden="true" className="pointer-events-none absolute -left-40 -top-32 size-[520px] rounded-full bg-accent opacity-70 blur-[110px]" />
        <div aria-hidden="true" className="pointer-events-none absolute -bottom-20 -right-36 size-[440px] rounded-full bg-[#ff6fa5] opacity-55 blur-[120px]" />
        <div aria-hidden="true" className="pointer-events-none absolute left-[40%] top-[40%] size-[300px] rounded-full bg-[#36d6c3] opacity-35 blur-[110px]" />
        <div className="relative flex items-center gap-2.5 text-[22px] font-black tracking-tight">
          <span className="inline-flex size-10 items-center justify-center rounded-[14px] border border-white/30 bg-white/15">
            <MessageCircle size={20} aria-hidden="true" />
          </span>
          게시판
        </div>
        <div className="relative max-w-[460px]">
          <h2 className="text-3xl font-black leading-tight tracking-tight fold2:text-[44px] fold2:leading-[1.22]">
            회사에서 가장
            <br />
            편한 대화방
          </h2>
          <p className="mt-4 text-[15px] leading-relaxed text-white/85 fold2:text-[17px]">
            점심 메뉴부터 업무 꿀팁까지,
            <br />
            동료들과 가볍게 나눠 보세요.
          </p>
        </div>
        <p className="relative hidden text-sm text-white/70 fold2:block">회원만 글을 읽고 쓸 수 있는 공간이에요</p>
      </section>
      <section className="flex flex-1 items-center justify-center px-5 py-10 fold2:px-6 fold2:py-12">
        <div className="flex w-full max-w-[400px] flex-col gap-[18px]">{children}</div>
      </section>
    </div>
  );
}

/** 폼 아래의 「다른 화면으로」 줄 — 가입 ↔ 로그인. */
export function AuthSwitch({ lead, to, label, state }: { lead: string; to: string; label: string; state?: unknown }) {
  return (
    <>
      <div className="flex items-center gap-3 text-[13px] text-ink-mute">
        <span className="h-px flex-1 bg-ink/10" />
        {lead}
        <span className="h-px flex-1 bg-ink/10" />
      </div>
      <Link
        to={to}
        state={state}
        className="inline-flex h-[52px] items-center justify-center rounded-2xl border-[1.5px] border-ink/10 bg-white text-[15px] font-bold hover:bg-accent-soft"
      >
        {label}
      </Link>
    </>
  );
}
