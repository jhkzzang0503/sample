import { Navigate, Outlet, useLocation } from 'react-router-dom';
import { useAuth } from '@/lib/auth';

/** 로그인하지 않았으면 로그인 화면으로 — 로그인하면 원래 열려던 주소로 돌아온다 (#1071). */
export function RequireAuth() {
  const { member, ready } = useAuth();
  const location = useLocation();
  if (!ready) return <p className="py-20 text-center text-ink-mute">불러오는 중…</p>;
  if (!member) return <Navigate to="/login" replace state={{ from: location.pathname + location.search }} />;
  return <Outlet />;
}
