import { Link, Outlet, useLocation } from 'react-router-dom';
import { parseCount } from '@/lib/author';
import { Bell, FileText, Home, Lock, LogOut, MessageCircle, PenLine, User } from 'lucide-react';
import { useState, type ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { useAuth } from '@/lib/auth';
import { Avatar } from '@/components/Avatar';
import { AlertBell } from '@/components/AlertBell';
import { HeaderSearchBox, SearchButton } from '@/components/HeaderSearch';
import { AlertsProvider } from '@/lib/alerts';
import { Button } from '@/components/ui/button';

type Item = { label: string; icon: ReactNode; to?: string; match?: (path: string) => boolean };

// to 가 없는 것은 아직 못 쓰는 자리 — 비활성으로 보인다.
// 홈은 `/` · 게시판 목록은 `/boards` (#1122). 글 상세(/posts/…)에서도 「게시판」이 선택돼 보인다.
const MENU: Item[] = [
  { label: '홈', icon: <Home size={18} />, to: '/', match: (p) => p === '/' },
  { label: '게시판', icon: <FileText size={18} />, to: '/boards', match: (p) => p === '/boards' || p.startsWith('/posts/') },
  { label: '글쓰기', icon: <PenLine size={18} />, to: '/write', match: (p) => p === '/write' },
  { label: '알림', icon: <Bell size={18} />, to: '/alerts', match: (p) => p === '/alerts' },
  { label: '내 정보', icon: <User size={18} />, to: '/profile', match: (p) => p === '/profile' },
];

// 관리자에게만 보이는 줄 (#1114) — 시안에 없는 진입 줄. 막는 것은 서버다.
const ADMIN_ITEM: Item = { label: '관리자', icon: <Lock size={18} />, to: '/admin', match: (p) => p === '/admin' };

const base = 'inline-flex h-10 items-center justify-center gap-2 whitespace-nowrap rounded-xl px-2.5 text-[15px] xs:px-3.5';
// 휴대폰에서는 글자만 — 360px 에서도 다섯 개가 다 보인다. 아이콘은 560px 부터.
const icon = 'hidden xs:inline-flex';

function MenuItem({ item, path, to, className }: { item: Item; path: string; to?: string; className?: string }) {
  if (!item.to) {
    return (
      <span aria-disabled="true" title="준비 중" className={cn(base, 'cursor-not-allowed text-ink-mute/70', className)}>
        <span className={icon}>{item.icon}</span>
        {item.label}
      </span>
    );
  }
  const active = item.match?.(path) ?? false;
  return (
    <Link
      to={to ?? item.to}
      aria-current={active ? 'page' : undefined}
      className={cn(base, className, active ? 'bg-white font-extrabold text-ink shadow-sm' : 'text-ink-sub hover:bg-white/70')}
    >
      <span className={icon}>{item.icon}</span>
      {item.label}
    </Link>
  );
}

/** 공통 틀 — 머리 · 왼쪽 메뉴(900px 이상) · 본문. 좁으면 메뉴가 머리 아래 한 줄로 옮겨 간다 (#1070). */
export function Layout() {
  return (
    <AlertsProvider>
      <Frame />
    </AlertsProvider>
  );
}

function Frame() {
  const { pathname, search } = useLocation();
  // 게시판을 보고 있을 때는 메뉴의 「글쓰기」도 그 게시판이 골라진 채 열린다
  const viewing = pathname === '/boards' ? parseCount(new URLSearchParams(search).get('board')) : null;
  const writeTo = viewing !== null ? `/write?board=${viewing}` : undefined;
  const { member, logout } = useAuth();
  const menu = member?.admin ? [...MENU, ADMIN_ITEM] : MENU;
  const [outError, setOutError] = useState('');
  const [outBusy, setOutBusy] = useState(false);
  // 로그아웃이 되면 로그인 상태가 비어 RequireAuth 가 로그인 화면으로 보낸다. 안 되면 로그인 상태를 두고 알린다.
  const out = async () => {
    if (outBusy) return;
    setOutError('');
    setOutBusy(true);
    try {
      await logout();
    } catch {
      setOutError('로그아웃하지 못했습니다. 다시 시도해 주세요');
    } finally {
      setOutBusy(false);
    }
  };
  return (
    <div className="relative min-h-screen">
      {/* 은은한 색 번짐 — 장식. 넘친 부분은 이 상자 안에서 잘려 페이지 너비에 영향이 없다. */}
      <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
        <div className="drift absolute -right-32 -top-40 size-[520px] rounded-full bg-[#ffc53d] opacity-30 blur-[130px]" />
        <div className="drift absolute -left-32 top-[420px] size-[460px] rounded-full bg-accent opacity-20 blur-[130px] [--anim-delay:-6s]" />
      </div>

      <header className="sticky top-0 z-10 border-b border-line bg-white/70 backdrop-blur">
        <div className="mx-auto flex max-w-[1180px] items-center gap-3 px-4 py-3 fold:px-6">
          <Link to="/" className="flex items-center gap-2.5 text-xl font-black tracking-tight">
            <span className="inline-flex size-9 items-center justify-center rounded-xl bg-gradient-to-br from-accent to-violet-500 text-white shadow-md shadow-accent/30">
              <MessageCircle size={20} />
            </span>
            우리끼리
          </Link>
          <HeaderSearchBox />
          <div className="ml-auto flex min-w-0 items-center gap-2">
            <SearchButton />
            <AlertBell />
            {member && (
              <span className="flex min-w-0 items-center gap-2 text-sm font-bold" title={`@${member.loginId}`}>
                <Avatar name={member.nickname} photo={member.photo} className="size-8 text-sm" />
                <span className="hidden max-w-[140px] truncate xs:inline">{member.nickname}</span>
              </span>
            )}
            {/* 휴대폰(560px 미만)에서는 검색 단추가 늘어난 만큼 글자를 줄여 아이콘만 — 머리가 넘치지 않게 (#1124) */}
            <Button variant="outline" size="sm" onClick={out} disabled={outBusy} aria-label="로그아웃" className="max-xs:px-2.5">
              <LogOut size={15} aria-hidden="true" />
              <span className="hidden xs:inline">로그아웃</span>
            </Button>
          </div>
        </div>
        {outError && (
          <p role="alert" className="mx-auto max-w-[1180px] px-4 pb-2 text-sm font-semibold text-danger fold:px-6">
            {outError}
          </p>
        )}
        <nav
          aria-label="메뉴"
          data-dense={menu.length > MENU.length}
          className="mx-auto flex max-w-[1180px] gap-1 overflow-x-auto px-3 pb-2 [scrollbar-width:none] max-xs:data-[dense=true]:gap-0.5 md:hidden [&::-webkit-scrollbar]:hidden"
        >
          {menu.map((it) => (
            <MenuItem key={it.label} item={it} path={pathname} to={it.to === '/write' ? writeTo : undefined}
              // 관리자는 여섯 개 — 560px 미만에서만 좁혀 360px 에 다 보이게 한다(일반 회원 다섯 개는 그대로)
              className={cn('flex-1', menu.length > MENU.length && 'max-xs:px-1 max-xs:text-sm')}
            />
          ))}
        </nav>
      </header>

      <div className="relative mx-auto flex max-w-[1180px] gap-6 px-4 py-6 fold:px-6">
        <nav aria-label="왼쪽 메뉴" className="hidden w-[200px] shrink-0 flex-col gap-1 md:flex fold2:w-[220px]">
          {menu.map((it) => (
            <MenuItem key={it.label} item={it} path={pathname} to={it.to === '/write' ? writeTo : undefined} className="justify-start" />
          ))}
        </nav>
        <main className="min-w-0 flex-1">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
