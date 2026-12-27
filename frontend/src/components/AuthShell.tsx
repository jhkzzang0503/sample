import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { MessageCircle } from 'lucide-react';
import { ThemeToggle } from '@/components/ThemeToggle';

/** 로그인 · 가입 화면의 틀 — 시안의 둘로 나뉜 모양(왼쪽 소개 · 오른쪽 폼). 1000px 아래에서는 소개가 위로 올라온다 (#1071).
    intro 로 왼쪽 글을 바꾸고(가입), cards 로 떠다니는 카드를 둔다(로그인 · 꾸밈이라 1000px 아래에서는 숨는다) (#1159). */
export function AuthShell({ children, intro, cards, phoneCards }: { children: ReactNode; intro?: ReactNode; cards?: ReactNode; phoneCards?: ReactNode }) {
  return (
    <div className="flex min-h-screen flex-col bg-page fold2:flex-row">
      <section
        className={`relative flex flex-col overflow-hidden bg-[#13103a] px-6 py-7 text-white fold2:flex-1 fold2:px-14 fold2:py-12 ${
          cards ? 'max-fold2:py-5 [--drift-t:12s] [--drift-x:70px] [--drift-y:50px] [--drift-s:1.2]' : 'gap-8 fold2:justify-between fold2:gap-10'
        }`}
      >
        {/* 1000px 아래(소개가 위로 올라온 좁은 화면)에서는 빛을 그 상자에 맞게 줄이고 더 크게 움직여 움직임이 보이게 한다 (#1189) */}
        <div
          aria-hidden="true"
          className="drift pointer-events-none absolute -left-40 -top-32 size-[520px] rounded-full bg-accent opacity-70 blur-[110px] max-fold2:-left-20 max-fold2:-top-20 max-fold2:size-[260px] max-fold2:blur-[60px] max-fold2:[--drift-x:90px] max-fold2:[--drift-y:50px]"
        />
        <div
          aria-hidden="true"
          className="drift pointer-events-none absolute -bottom-20 -right-36 size-[440px] rounded-full bg-[#ff6fa5] opacity-55 blur-[120px] [--anim-delay:-4s] max-fold2:-bottom-12 max-fold2:-right-16 max-fold2:size-[220px] max-fold2:blur-[60px] max-fold2:[--drift-x:90px] max-fold2:[--drift-y:50px]"
        />
        <div
          aria-hidden="true"
          className="drift pointer-events-none absolute left-[40%] top-[40%] size-[300px] rounded-full bg-[#36d6c3] opacity-35 blur-[110px] [--anim-delay:-8s] max-fold2:size-[160px] max-fold2:blur-[50px] max-fold2:[--drift-x:90px] max-fold2:[--drift-y:50px]"
        />
        <div className="relative flex items-center gap-2.5 text-[22px] font-black tracking-tight">
          <span className="inline-flex size-10 items-center justify-center rounded-[14px] border border-white/30 bg-white/15">
            <MessageCircle size={20} aria-hidden="true" />
          </span>
          우리끼리
        </div>
        {intro ?? (
          <div className={`relative max-w-[460px] ${cards ? 'mt-5 fold2:mt-16' : ''}`}>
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
        )}
        {cards ? (
          <>
            <div aria-hidden="true" className="relative mt-8 hidden min-h-[300px] flex-1 fold2:block">
              {cards}
            </div>
            {/* 좁은 화면(사람 결정 · 시안은 숨김) — 작은 카드 둘만 띄운다. 글 · 입력 칸과 겹치지 않는 자기 자리가 있고 읽어 주는 도구에는 읽히지 않는다 (#1189) */}
            {phoneCards && (
              <div aria-hidden="true" className="relative mt-3 h-[104px] fold2:hidden">
                {phoneCards}
              </div>
            )}
          </>
        ) : (
          <p className="relative hidden text-sm text-white/70 fold2:block">회원만 글을 읽고 쓸 수 있는 공간이에요</p>
        )}
      </section>
      <section className="relative flex flex-1 items-center justify-center px-5 py-7 fold2:px-6 fold2:py-12">
        <ThemeToggle className="absolute right-3 top-3" />
        <div className="flex w-full max-w-[400px] flex-col gap-[18px]">{children}</div>
      </section>
    </div>
  );
}

const glass = 'absolute backdrop-blur-[18px] backdrop-saturate-[1.4] float';

/** 로그인 왼쪽의 떠다니는 카드 세 장 — 시안의 자리 · 모양 · 엇갈린 박자. 예시 글이라 실제 수처럼 읽히는 「지금 47명」은 수를 뺐다 (#1159). */
export function LoginCards() {
  return (
    <>
      <div className={`${glass} left-0 top-2.5 box-border w-[300px] max-w-full rounded-[20px] border border-white/20 bg-white/10 px-[18px] py-4`}>
        <div className="flex items-center gap-2 text-[13px]">
          <span className="inline-flex size-7 items-center justify-center rounded-full bg-[#e8f3ff] text-xs font-extrabold text-[#1b64da]">이</span>
          <b>이수진</b>
          <span className="text-white/70">· 20분 전</span>
        </div>
        <div className="mt-2 text-[15px] font-bold">점심 맛집 지도 같이 만들어요</div>
        <div className="mt-2.5 flex gap-3 text-[13px] text-white/80">
          <span>♥ 42</span>
          <span>댓글 18</span>
        </div>
      </div>
      <div
        className={`${glass} left-[clamp(0px,calc(100%-270px),190px)] top-[150px] box-border w-[270px] rounded-[20px] on-light bg-white/90 px-4 py-3.5 text-ink shadow-[0_20px_50px_rgba(0,0,0,0.3)] [--anim-delay:-2s]`}
      >
        <div className="text-xs font-extrabold text-[#c2410c]">오늘의 투표</div>
        <div className="mt-2 text-sm font-bold">연말 회식, 어떤 메뉴?</div>
        <div className="relative mt-2.5 h-[30px] overflow-hidden rounded-[9px] bg-[#f0f1f3]">
          <span className="absolute inset-y-0 left-0 right-[62%] bg-accent/20" />
          <span className="relative flex justify-between px-2.5 text-[13px] leading-[30px]">
            <span>한식 · 고기</span>
            <b>38%</b>
          </span>
        </div>
      </div>
      <div
        className={`${glass} left-[30px] top-[250px] inline-flex items-center gap-2 rounded-[14px] border border-white/25 bg-white/15 px-3.5 py-2.5 text-[13px] [--anim-delay:-4s]`}
      >
        <span className="size-2 rounded-full bg-[#5cf2c8] shadow-[0_0_0_4px_rgba(92,242,200,0.3)]" />
        지금 동료들이 이야기 중
      </div>
    </>
  );
}

/** 좁은 화면의 작은 카드 둘 — 위 카드의 줄인 모양. 같은 float 박자로 떠다닌다 (#1189). */
export function LoginPhoneCards() {
  return (
    <>
      <div className={`${glass} left-0 top-0 box-border w-[220px] max-w-[66%] rounded-2xl border border-white/20 bg-white/10 px-3.5 py-2.5`}>
        <div className="flex items-center gap-2 text-xs">
          <span className="inline-flex size-6 items-center justify-center rounded-full bg-[#e8f3ff] text-[11px] font-extrabold text-[#1b64da]">이</span>
          <b>이수진</b>
          <span className="text-white/70">· 20분 전</span>
        </div>
        <div className="mt-1.5 truncate text-sm font-bold">점심 맛집 지도 같이 만들어요</div>
      </div>
      <div className={`${glass} right-0 top-[72px] inline-flex items-center gap-2 rounded-[14px] border border-white/25 bg-white/20 px-3 py-2 text-xs [--anim-delay:-3s]`}>
        <span className="size-2 rounded-full bg-[#5cf2c8] shadow-[0_0_0_4px_rgba(92,242,200,0.3)]" />
        지금 동료들이 이야기 중
      </div>
    </>
  );
}

/** 가입 왼쪽 — 입력한 닉네임이 동료들에게 어떻게 보일지 바로 보여 준다 (서버를 부르지 않는다 · #1159). */
export function SignupIntro({ nickname }: { nickname: string }) {
  const name = nickname.trim();
  return (
    <div className="relative max-w-[420px]">
      <h2 className="text-3xl font-black leading-tight tracking-tight fold2:text-[38px] fold2:leading-[1.25]">
        동료들에게
        <br />
        이렇게 보여요
      </h2>
      <div className="mt-7 flex items-center gap-3.5 rounded-[22px] on-light bg-white/95 p-5 text-ink backdrop-blur-[18px]">
        <span className="inline-flex size-[54px] flex-none items-center justify-center rounded-full bg-gradient-to-br from-[#ffd9a0] to-[#ffb4c6] text-[21px] font-black text-[#7a3d00]">
          {name ? Array.from(name)[0] : '나'}
        </span>
        <span className="flex min-w-0 flex-col gap-0.5">
          <b className="break-words text-[17px]">{name || '내 닉네임'}</b>
          <span className="text-sm text-ink-sub">방금 가입했어요. 잘 부탁드려요!</span>
        </span>
      </div>
      <p className="mt-[18px] text-[15px] leading-relaxed text-white/85">닉네임은 나중에 내 정보에서 바꿀 수 있어요.</p>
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
        className="inline-flex h-[52px] items-center justify-center rounded-2xl border-[1.5px] border-ink/10 bg-surface text-[15px] font-bold hover:bg-accent-soft"
      >
        {label}
      </Link>
    </>
  );
}
