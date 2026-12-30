import { useQueryClient, type Query } from '@tanstack/react-query';
import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { ApiError, bumpAuthGen, currentAuthGen, login as apiLogin, logout as apiLogout, me, setSuspendedHandler, setUnauthorizedHandler, type Member } from '@/api';
import { dropDraftExcept, dropNotesExcept, forgetDrafts, runRescues } from '@/lib/draft';

type Auth = {
  /** 로그인한 회원 — 없으면 null. ready 가 false 인 동안은 아직 모른다. */
  member: Member | null;
  ready: boolean;
  /** 서버에 닿지 못해 로그인 여부를 알 수 없을 때의 안내(없으면 빈 문자열). 401 이 아닌 실패는 「로그인 안 함」이 아니다. */
  loadError: string;
  /** 로그인해 있다가 세션이 끝나 로그인 화면으로 온 경우 true — 안내 한 줄을 보인다. */
  sessionEnded: boolean;
  /** 세션이 끝난 까닭이 이용 정지인가 — 스스로 보낸 확인이 먼저 안 것도 기억한다 (#1503). sessionEnded 일 때만 보인다. */
  suspended: boolean;
  /** 스스로 로그아웃한 것인가 — 로그인 화면에 보던 주소를 싣지 않는다 (#1287). 세션이 끝난 것은 false */
  signedOut: boolean;
  retry: () => void;
  login: (loginId: string, password: string) => Promise<void>;
  /** 성공했거나, 이미 끝난 세션(401)이거나, 답을 기다리는 사이 화면이 이미 로그인 화면이 됐을 때 상태를 비운다. 그 밖의 실패는 던지고 로그인 상태를 둔다. */
  logout: () => Promise<void>;
  /** 내 정보를 고친 뒤 머리의 닉네임 등을 새 값으로 (#1112). 그 사이 로그아웃 · 다른 로그인이 있었으면 건드리지 않는다. */
  setProfile: (m: Member, gen: number) => void;
};

const AuthContext = createContext<Auth | null>(null);

/** 로그인 상태 — 처음 열 때 서버에 물어 보고, 세션이 끝나 401 이 오면 비운다 (#1071). */
export function AuthProvider({ children }: { children: ReactNode }) {
  const [member, setMemberState] = useState<Member | null>(null);
  const memberRef = useRef<Member | null>(null);
  const [ready, setReady] = useState(false);
  const [loadError, setLoadError] = useState('');
  const [sessionEnded, setSessionEnded] = useState(false);
  const [signedOut, setSignedOut] = useState(false);
  const [suspended, setSuspended] = useState(false);
  const [tick, setTick] = useState(0);
  // 회원이 바뀌는 세 자리(로그인 · 로그아웃 · 세션 끝)에서 받아 둔 서버 자료를 지운다 (#1250) — 앞 회원의 자료가 뒤 회원에게도, 메모리에도 남지 않게.
  // 화면이 보고 있지 않은 것은 바로 지운다. 보고 있는 것은 그 화면이 내려갈 때 지운다:
  // 보고 있는 것을 바로 지우면(clear) 받는 중이던 요청의 결과가 버려져 그 화면이 「불러오는 중」에 멈춘다.
  const queryClient = useQueryClient();
  const leaving = useRef(new WeakSet<Query>());
  const dropCached = useCallback(() => {
    queryClient.removeQueries({ type: 'inactive' });
    for (const q of queryClient.getQueryCache().findAll({ type: 'active' })) leaving.current.add(q);
  }, [queryClient]);
  useEffect(() => {
    const cache = queryClient.getQueryCache();
    return cache.subscribe((e) => {
      if (e.type === 'observerRemoved' && e.query.getObserversCount() === 0 && leaving.current.has(e.query)) cache.remove(e.query);
    });
  }, [queryClient]);

  const setMember = useCallback((m: Member | null) => {
    memberRef.current = m;
    setMemberState(m);
  }, []);

  useEffect(() => {
    let alive = true;
    // 요청을 보낸 뒤 로그인 · 로그아웃이 있었으면(번호가 바뀌었으면) 그 응답은 상태에 쓰지 않는다
    setUnauthorizedHandler((gen) => {
      if (!alive || gen !== currentAuthGen()) return;
      if (memberRef.current) {
        runRescues(); // 화면이 내려가기 전에 쓰던 것을 맡긴다 (#1243)
        setSessionEnded(true);
      }
      setMember(null);
      dropCached();
    });
    // 보통의 401 보다 늦게 와도 안내가 바뀌도록 state 로 둔다
    setSuspendedHandler((gen, on) => {
      if (alive && gen === currentAuthGen()) setSuspended(on);
    });
    return () => {
      alive = false;
      setUnauthorizedHandler(() => {});
      setSuspendedHandler(() => {});
    };
  }, [setMember, dropCached]);

  useEffect(() => {
    let alive = true;
    const gen = currentAuthGen();
    me()
      .then((m) => alive && gen === currentAuthGen() && setMember(m))
      .catch((e) => {
        if (!alive || gen !== currentAuthGen()) return;
        if (e instanceof ApiError && e.status === 401) setMember(null);
        else setLoadError(e instanceof Error ? e.message : '서버에 연결할 수 없습니다');
      })
      .finally(() => alive && setReady(true));
    return () => {
      alive = false;
    };
  }, [tick, setMember]);

  const retry = useCallback(() => {
    setLoadError('');
    setReady(false);
    setTick((t) => t + 1);
  }, []);

  const login = useCallback(
    async (loginId: string, password: string) => {
      const m = await apiLogin(loginId, password);
      bumpAuthGen();
      dropCached();
      dropDraftExcept(m.loginId);
      dropNotesExcept(m.loginId);
      setSessionEnded(false);
      setSuspended(false);
      setSignedOut(false);
      setReady(true); // 첫 /me 가 아직 오지 않았어도 로그인했으니 「불러오는 중」을 끝낸다
      setLoadError('');
      setMember(m);
    },
    [setMember, dropCached],
  );

  const logout = useCallback(async () => {
    const gen = currentAuthGen();
    // 답을 받기 전에 켠다 — 이미 끝난 세션이면 401 처리가 먼저 화면을 내리는데, 그때도 보던 주소를 싣지 않게
    setSignedOut(true);
    try {
      await apiLogout();
    } catch (e) {
      // 이미 끝난 세션이면 로그아웃된 것과 같다. 답을 기다리는 사이 다른 요청의 401 로 화면이 이미 내려갔을 때도 같다 (#1354)
      if (!(e instanceof ApiError && e.status === 401) && memberRef.current) {
        setSignedOut(false);
        throw e;
      }
    }
    // 응답을 기다리는 사이 새로 로그인했으면(번호가 바뀌었으면) 새 로그인 상태를 건드리지 않는다
    if (gen !== currentAuthGen()) return;
    bumpAuthGen();
    dropCached();
    forgetDrafts(); // 스스로 나간 것 — 맡긴 글을 남기지 않는다 (#1287)
    setSessionEnded(false);
    setSuspended(false);
    setMember(null);
  }, [setMember, dropCached]);

  const setProfile = useCallback(
    (m: Member, gen: number) => {
      if (gen === currentAuthGen() && memberRef.current) setMember(m);
    },
    [setMember],
  );

  const value = useMemo(
    () => ({ member, ready, loadError, sessionEnded, suspended, signedOut, retry, login, logout, setProfile }),
    [member, ready, loadError, sessionEnded, suspended, signedOut, retry, login, logout, setProfile],
  );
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

/**
 * 「목록」이 돌아갈 곳(글을 연 곳) — 앱 안 주소만 받는다(바깥 주소 · 로그인 화면은 받지 않는다). 없거나 틀리면 undefined (#1243).
 * 로그인을 다녀와도 잊지 않게 로그인 화면으로 갈 때 함께 실어 보낸다.
 */
export function safeBack(from: unknown): string | undefined {
  const s = safeNext(from);
  return s === '/' && from !== '/' ? undefined : s;
}
