import { Link, Outlet, useLocation, useNavigationType } from 'react-router-dom';
import { parseCount } from '@/lib/author';
import { Bell, FileText, Home, Lock, LogOut, MessageCircle, PenLine, Plus, User } from 'lucide-react';
import { useEffect, useState, type ReactNode } from 'react';
import { cn } from '@/lib/utils';
import { useAuth } from '@/lib/auth';
import { useFlash } from '@/lib/flash';
import { Avatar } from '@/components/Avatar';
import { AlertBell, CountBadge } from '@/components/AlertBell';
import { HeaderSearchBox, SearchButton } from '@/components/HeaderSearch';
import { AlertsProvider, adminName, alertsName, useAlerts } from '@/lib/alerts';
import { Button } from '@/components/ui/button';
import { ThemeToggle } from '@/components/ThemeToggle';
import { GLOWS, glowIdFor, lightStyle, trimSlash } from '@/lib/glow';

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

const base = 'inline-flex h-10 items-center justify-center gap-2 whitespace-nowrap rounded-xl px-3.5 text-[15px]';
// 위 한 줄 메뉴는 560px 부터 보이고(그 아래는 아래 고정 메뉴) 아이콘도 함께 보인다.
const icon = 'inline-flex';

function MenuItem({ item, path, to, className }: { item: Item; path: string; to?: string; className?: string }) {
  const { reports } = useAlerts();
  const waiting = item.to === '/admin' ? reports : 0;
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
      aria-label={waiting > 0 ? adminName(item.label, waiting) : undefined}
      className={cn(base, 'relative', className, active ? 'bg-raised font-extrabold text-ink shadow-sm' : 'text-ink-sub hover:bg-surface/70')}
    >
      {/* 숫자는 위 한 줄 메뉴에서는 아이콘에 겹치고(마지막 칸이 좁은 폭에서 잘려도 보인다), 왼쪽 메뉴에서는 줄의 오른쪽 끝 (#1363) */}
      <span className={cn(icon, waiting > 0 && 'relative md:static')}>
        {item.icon}
        <CountBadge drawn n={waiting} className="-right-1.5 -top-2.5 md:right-3 md:top-[11px]" />
      </span>
      {item.label}
    </Link>
  );
}

// 휴대폰(560px 미만)의 아래 메뉴 — 홈 · 게시판 · 알림 · 내 정보 (글쓰기는 떠 있는 단추). 휴대폰 시안 (#1189)
// 관리자에게만 「관리자」 칸이 하나 더 있다 — 내 정보 화면의 단추도 그대로 (#1457)
const DOCK: Item[] = [MENU[0], MENU[1], MENU[3], MENU[4]];

function DockItem({ item, path }: { item: Item; path: string }) {
  const { unread, reports } = useAlerts();
  const waiting = item.to === '/admin' ? reports : 0;
  const cls = 'relative flex min-h-11 flex-col items-center justify-center gap-1 text-[11px]';
  const inner = (
    <>
      {waiting > 0 ? (
        <span className="relative">
          {item.icon}
          <CountBadge drawn n={waiting} className="-right-2.5 -top-2" />
        </span>
      ) : (
        item.icon
      )}
      {item.label}
    </>
  );
  if (!item.to) {
    return (
      <span aria-disabled="true" title="준비 중" className={cn(cls, 'cursor-not-allowed text-ink-mute/60')}>
        {inner}
      </span>
    );
  }
  const active = item.match?.(path) ?? false;
  const isAlert = item.to === '/alerts';
  return (
    <Link
      to={item.to}
      aria-current={active ? 'page' : undefined}
      aria-label={isAlert && unread > 0 ? alertsName(unread) : waiting > 0 ? adminName(item.label, waiting) : undefined}
      className={cn(cls, active ? 'font-extrabold text-accent-text' : 'text-ink-mute')}
    >
      {inner}
      {isAlert && unread > 0 && <span aria-hidden="true" className="absolute left-[54%] top-2 size-2 rounded-full bg-[#f04452]" />}
    </Link>
  );
}

/** 공통 틀 — 머리 · 왼쪽 메뉴(900px 이상) · 본문. 560 ~ 899px 에서는 메뉴가 머리 아래 한 줄로(#1070), 560px 미만에서는 화면 아래 고정 메뉴로 옮겨 간다 (#1189). */
export function Layout() {
  return (
    <AlertsProvider>
      <Frame />
    </AlertsProvider>
  );
}

function Frame() {
  const loc = useLocation();
  const navType = useNavigationType();
  const { search } = loc;
  // 주소 끝의 `/` 는 뗀다 — 빛 · 메뉴 · 글쓰기 단추가 같은 주소로 견준다
  const pathname = trimSlash(loc.pathname);
  // 게시판을 보고 있을 때는 메뉴의 「글쓰기」도 그 게시판이 골라진 채 열린다
  const viewing = pathname === '/boards' ? parseCount(new URLSearchParams(search).get('board')) : null;
  const writeTo = viewing !== null ? `/write?board=${viewing}` : undefined;
  const { member, logout } = useAuth();
  const flash = useFlash(); // 화면을 옮긴 뒤의 짧은 안내 (#1243)
  const glow = GLOWS[glowIdFor(pathname)];
  // 새 화면으로 옮기거나(경로가 바뀜) 쪽을 넘기면(?page= 가 바뀜) 앞 화면의 스크롤 자리가 남지 않게 맨 위에서 시작한다 — 폭과 상관없이(#1243).
  // 같은 화면에서 탭 · 정렬만 바꾸는 것은 건드리지 않는다. 뒤로 · 앞으로 가기(POP)도 건드리지 않는다 — 목록은 자료가 온 뒤 보던 자리로 되돌린다(lib/scroll.ts).
  const pageParam = new URLSearchParams(search).get('page') ?? '';
  useEffect(() => {
    if (navType !== 'POP') window.scrollTo(0, 0);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 경로 · ?page= 가 바뀔 때만 맨 위로 간다 — 안에서 읽는 navType 이 바뀌었다고 다시 올리면 안 된다
  }, [pathname, pageParam]);
  // 글쓰기 · 고치기 화면에서는 떠 있는 글쓰기 단추를 숨기고, 글 상세에서도 숨긴다(아래 댓글 입력줄을 가린다). 관리자 화면에서도 숨긴다(표의 처리 단추를 가린다 · #1128)
  const showFab = pathname !== '/write' && pathname !== '/admin' && !/^\/posts\/[^/]+(\/edit)?$/.test(pathname);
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
      {/* 은은한 색 번짐 — 장식. 화면(주소)마다 값이 다르다(lib/glow.ts). 넘친 부분은 이 상자 안에서 잘려 페이지 너비에 영향이 없다. */}
      <div aria-hidden="true" className="glow-box pointer-events-none absolute inset-0 overflow-hidden">
        {glow.map((l, i) => (
          <div key={i} className={cn('glow drift', l.phone === false && 'max-xs:hidden')} style={lightStyle(l, i)} />
        ))}
      </div>

      <header className="sticky top-0 z-10 border-b border-line bg-bar/70 backdrop-blur">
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
            <ThemeToggle />
            {/* 휴대폰의 머리는 로고 + 돋보기 + 테마 단추(#1129)뿐 — 알림은 아래 메뉴 · 로그아웃은 내 정보 화면에서 (#1189) */}
            <div className="contents max-xs:hidden">
              <AlertBell />
              {member && (
                <span className="flex min-w-0 items-center gap-2 text-sm font-bold" title={`@${member.loginId}`}>
                  <Avatar name={member.nickname} photo={member.photo} className="size-8 text-sm" />
                  <span className="max-w-[140px] truncate">{member.nickname}</span>
                </span>
              )}
              <Button variant="outline" size="sm" onClick={out} disabled={outBusy}>
                <LogOut size={15} aria-hidden="true" />
                로그아웃
              </Button>
            </div>
          </div>
        </div>
        {outError && (
          <p role="alert" className="mx-auto max-w-[1180px] px-4 pb-2 text-sm font-semibold text-danger fold:px-6">
            {outError}
          </p>
        )}
        <nav aria-label="메뉴" className="mx-auto flex max-w-[1180px] gap-1 overflow-x-auto px-3 pb-2 [scrollbar-width:none] max-xs:hidden md:hidden [&::-webkit-scrollbar]:hidden">
          {/* 관리자는 칸이 하나 더 있어 560px 에서 넘친다 — 칸 안의 여백을 줄인다 (#1457) */}
          {menu.map((it) => (
            <MenuItem key={it.label} item={it} path={pathname} to={it.to === '/write' ? writeTo : undefined} className={cn('flex-1', member?.admin && 'gap-1.5 px-2')} />
          ))}
        </nav>
      </header>

      <div className="relative mx-auto flex max-w-[1180px] gap-6 px-4 py-6 max-xs:pb-[calc(var(--dock)+88px)] fold:px-6">
        <nav aria-label="왼쪽 메뉴" className="hidden w-[200px] shrink-0 flex-col gap-1 md:flex fold2:w-[220px]">
          {menu.map((it) => (
            <MenuItem key={it.label} item={it} path={pathname} to={it.to === '/write' ? writeTo : undefined} className="justify-start" />
          ))}
        </nav>
        <main className="min-w-0 flex-1">
          <Outlet />
        </main>
      </div>

      {showFab && (
        <Link
          to={writeTo ?? '/write'}
          aria-label="글쓰기"
          className="fixed bottom-[calc(var(--dock)+20px)] right-[18px] z-20 inline-flex size-[58px] items-center justify-center rounded-[20px] bg-gradient-to-br from-accent via-[#a35bf7] to-[#ff6fa5] text-white shadow-[0_12px_28px_rgba(91,91,247,0.33)] xs:hidden"
        >
          <Plus size={26} strokeWidth={2.6} aria-hidden="true" />
        </Link>
      )}
      <nav
        aria-label="하단 메뉴"
        className={cn(
          'fixed inset-x-0 bottom-0 z-20 grid h-[var(--dock)] items-stretch border-t border-ink/5 bg-bar/85 pb-[calc(8px+env(safe-area-inset-bottom,0px))] backdrop-blur-lg xs:hidden',
          member?.admin ? 'grid-cols-5' : 'grid-cols-4',
        )}
      >
        {(member?.admin ? [...DOCK, ADMIN_ITEM] : DOCK).map((it) => (
          <DockItem key={it.label} item={it} path={pathname} />
        ))}
      </nav>
      {flash && (
        <div role="status" className="toast pointer-events-none fixed inset-x-0 bottom-[calc(6rem+var(--dock))] z-30 flex justify-center fold:bottom-9">
          <span className="rounded-[14px] bg-toast/90 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,0.25)]">{flash}</span>
        </div>
      )}
    </div>
  );
}
