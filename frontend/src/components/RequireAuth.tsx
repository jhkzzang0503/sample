import { Navigate, Outlet, useLocation } from 'react-router-dom';
import { useAuth } from '@/lib/auth';
import { Button } from '@/components/ui/button';

/** 로그인하지 않았으면 로그인 화면으로 — 로그인하면 원래 열려던 주소로 돌아온다 (#1071). */
export function RequireAuth() {
  const { member, ready, loadError, signedOut, retry } = useAuth();
  const location = useLocation();
  if (!ready) return <main className="py-20 text-center text-ink-mute">불러오는 중…</main>;
  // 서버에 닿지 못한 것은 「로그인 안 함」이 아니다 — 로그인 화면으로 보내지 않고 다시 시도하게 한다
  if (!member && loadError) {
    return (
      <main className="mx-auto flex max-w-[420px] flex-col items-center gap-3 px-6 py-20 text-center">
        <div role="alert">
          <h1 className="text-lg font-extrabold">{loadError}</h1>
        </div>
        <p className="text-sm text-ink-mute">잠시 뒤 다시 시도해 주세요.</p>
        <Button variant="outline" onClick={retry}>
          다시 시도
        </Button>
      </main>
    );
  }
  if (!member) {
    // 스스로 로그아웃했으면 보던 주소를 싣지 않는다 — 다음에 누가 로그인해도 홈이 열린다 (#1287)
    const state = signedOut ? undefined : { from: location.pathname + location.search, back: (location.state as { from?: unknown } | null)?.from };
    return <Navigate to="/login" replace state={state} />;
  }
  return <Outlet />;
}
