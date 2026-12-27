import type { ReactNode } from 'react';

/** 목록 위 인사 카드 — 시안의 모양(제목 · 한 줄 설명 · 그림. 고른 게시판이면 이름(작은 글)과 한 줄 소개(큰 글)만 — 소개가 비면 그 줄을 감춘다). 숫자 · 통계는 aside 로 받은 것만 보인다(질문 게시판의 해결률 · 첫 답까지 — #1117). */
export function Hero({ eyebrow, title, sub, aside, children }: { eyebrow?: string; title?: string; sub?: string; aside?: ReactNode; children?: ReactNode }) {
  return (
    <section className="@container relative mb-5 flex flex-wrap items-center gap-4 overflow-hidden rounded-[28px] bg-gradient-to-br from-[#fff6d9] to-[#ffe7b0] px-5 py-6 xs:px-8 xs:py-8">
      <div className="relative min-w-0 flex-1 basis-[260px]">
        <span className="inline-flex items-center gap-1.5 text-[13px] font-extrabold text-[#8a5a00]">
          <span className="size-2 rounded-full bg-[#f5b800]" />
          {eyebrow ? `${eyebrow} 게시판` : '게시판'}
        </span>
        {title && <h1 className="mb-1 mt-2 text-2xl font-black tracking-tight xs:text-3xl">{title}</h1>}
        {sub && <p className="text-sm text-ink-sub xs:text-[15px]">{sub}</p>}
        {children}
      </div>
      {/* 그림 자리 — 글 · 숫자 칸과 같은 줄에 자리를 차지해 서로 겹치지 않는다. 카드 폭이 모자라면 그림을 감춘다 (#1244) */}
      <div aria-hidden="true" className={`relative hidden w-[190px] shrink-0 self-stretch ${aside ? '@min-[760px]:block' : '@min-[560px]:block'}`}>
        <svg aria-hidden="true" viewBox="0 0 190 150" className="absolute -bottom-9 right-0 h-[150px] w-[190px] xs:-bottom-11">
          <defs>
            <linearGradient id="hero-g" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" stopColor="#ffd45c" />
              <stop offset="1" stopColor="#ff9f1a" />
            </linearGradient>
          </defs>
          <circle cx="70" cy="80" r="52" fill="url(#hero-g)" />
          <path d="M44 66h52M44 82h52M44 98h30" stroke="#fff" strokeWidth="9" strokeLinecap="round" fill="none" />
          <rect x="118" y="30" width="62" height="40" rx="14" fill="#fff" />
          <path d="M134 50l7 7 13-14" stroke="#5b5bf7" strokeWidth="6" strokeLinecap="round" strokeLinejoin="round" fill="none" />
        </svg>
      </div>
      {aside && <div className="relative flex gap-2.5">{aside}</div>}
    </section>
  );
}
