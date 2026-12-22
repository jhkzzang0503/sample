import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { login as apiLogin, logout as apiLogout, me, setUnauthorizedHandler, type Member } from '@/api';

type Auth = {
  /** 로그인한 회원 — 없으면 null. ready 가 false 인 동안은 아직 모른다. */
  member: Member | null;
  ready: boolean;
  login: (loginId: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
};

const AuthContext = createContext<Auth | null>(null);

/** 로그인 상태 — 처음 열 때 서버에 물어 보고, 세션이 끝나 401 이 오면 비운다 (#1071). */
export function AuthProvider({ children }: { children: ReactNode }) {
  const [member, setMember] = useState<Member | null>(null);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let alive = true;
    setUnauthorizedHandler(() => alive && setMember(null));
    me()
      .then((m) => alive && setMember(m))
      .catch(() => alive && setMember(null))
      .finally(() => alive && setReady(true));
    return () => {
      alive = false;
      setUnauthorizedHandler(() => {});
    };
  }, []);

  const login = useCallback(async (loginId: string, password: string) => {
    setMember(await apiLogin(loginId, password));
  }, []);

  const logout = useCallback(async () => {
    try {
      await apiLogout();
    } finally {
      // 서버 응답과 관계없이 이 화면은 로그아웃 상태로 — 이미 끝난 세션이어도 같다
      setMember(null);
    }
  }, []);

  const value = useMemo(() => ({ member, ready, login, logout }), [member, ready, login, logout]);
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): Auth {
  const v = useContext(AuthContext);
  if (!v) throw new Error('AuthProvider 안에서만 쓸 수 있습니다');
  return v;
}

/** 로그인한 뒤 돌아갈 주소 — 앱 안의 경로만 받는다(//다른사이트 · 역슬래시 · 로그인 화면 자신은 거른다). */
export function safeNext(from: unknown): string {
  if (typeof from !== 'string' || !/^\/(?![/\\])[^\s]*$/.test(from)) return '/';
  if (/^\/(login|signup)(?:[/?#]|$)/.test(from)) return '/';
  return from;
}
