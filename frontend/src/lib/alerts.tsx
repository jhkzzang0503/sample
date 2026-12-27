import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { alertCount, ApiError, currentAuthGen, setHumanOkHandler } from '@/api';

/** 알림을 다시 확인하는 간격 — 실시간이 아니라 화면을 열 때와 30초마다 (#1120 · 질문 12). */
export const ALERT_POLL_MS = 30_000;

/** 99 를 넘으면 「99+」 — 서버 개수는 100 에서 멈춘다. */
export const countLabel = (n: number) => (n > 99 ? '99+' : String(n));
/** 알림으로 가는 것의 읽어 주는 이름 — 화면에 보이는 글(「알림」 · 개수)이 그대로 들어 있어야 한다 (#1354) */
export const alertsName = (unread: number) => (unread > 0 ? `안 읽은 알림 ${countLabel(unread)}` : '알림');
/** 관리자로 가는 것의 읽어 주는 이름 — 보이는 글 뒤에 처리할 신고 수 (#1363) */
export const adminName = (text: string, reports: number) => (reports > 0 ? `${text}, 처리할 신고 ${countLabel(reports)}` : text);

type Alerts = {
  /** 안 읽은 알림 수 (서버가 100 에서 멈춤) */
  unread: number;
  /** 처리할 신고 수 — 관리자가 아니면 0 (#1363) */
  reports: number;
  /** 한 번 확인이 끝날 때마다 올라간다 — 알림 화면이 목록을 새로 읽는 신호 */
  version: number;
  setUnread: (n: number) => void;
  /** 사람이 한 동작(읽음 등) 뒤에 서버 개수를 다시 받는다 — 100 에서 멈춘 개수를 낙관적으로 줄여 99 로 보이지 않게 */
  refresh: () => void;
};

const AlertsContext = createContext<Alerts | null>(null);

/**
 * 안 읽은 알림 수를 머리와 알림 화면이 함께 쓴다 (#1120). 로그인한 화면 틀(Layout) 안에서만 돈다 — 로그아웃하면 같이 사라진다.
 * - 열 때 한 번, 그다음 30초마다(탭이 숨은 동안은 쉬고 돌아오면 바로) 확인한다. 이 확인은 「스스로 보낸 요청」이라 서버가 로그인 만료를 늘리지 않는다.
 * - 확인이 401 을 받아도 로그인 화면으로 옮기지 않는다(긴 글을 쓰는 중일 수 있다) — 확인만 조용히 멈추고,
 *   사람이 다음에 누른 요청에서 보통의 401 처리가 돈다. 멈춘 뒤 사람 요청이 성공하거나 탭으로 돌아와 확인이 성공하면 다시 돈다.
 * - 늦게 온 응답 · 로그인이 바뀐 뒤의 응답은 버린다.
 */
export function AlertsProvider({ children }: { children: ReactNode }) {
  const [unread, setUnreadState] = useState(0);
  const [reports, setReports] = useState(0);
  const [version, setVersion] = useState(0);
  const seq = useRef(0);
  // 신고 수는 따로 순서를 본다 — 알림 화면이 안 읽은 수를 직접 정해도(setUnread) 오는 중이던 신고 수는 버리지 않는다 (#1363)
  const reportsSeq = useRef(0);
  const alive = useRef(true);
  const stopped = useRef(false);

  /** background — 스스로 하는 확인. probe — 멈춰 있어도 한 번 시험해 본다(탭으로 돌아왔을 때). */
  const check = useCallback(async (background: boolean, probe = false) => {
    if (background && stopped.current && !probe) return;
    const mine = ++seq.current;
    const gen = currentAuthGen();
    try {
      const r = await alertCount(background);
      if (!alive.current || gen !== currentAuthGen()) return;
      if (mine > reportsSeq.current) {
        reportsSeq.current = mine;
        setReports(r.reports ?? 0);
      }
      if (mine !== seq.current) return;
      stopped.current = false;
      setUnreadState(r.unread);
      setVersion((v) => v + 1);
    } catch (e) {
      // 확인이 401 — 화면을 옮기지 않고 확인만 멈춘다. 서버에 닿지 못한 것 같은 그 밖의 실패는 개수를 두고 다음 때 다시 한다.
      if (background && e instanceof ApiError && e.status === 401) stopped.current = true;
    }
  }, []);

  useEffect(() => {
    alive.current = true;
    stopped.current = false;
    void check(false);
    const timer = window.setInterval(() => {
      if (!document.hidden) void check(true);
    }, ALERT_POLL_MS);
    const onVisible = () => {
      if (!document.hidden) void check(true, true);
    };
    setHumanOkHandler(() => {
      stopped.current = false; // 사람이 한 요청이 성공했다 — 로그인이 살아 있으니 확인을 다시 돌린다
    });
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      alive.current = false;
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
      setHumanOkHandler(() => {});
    };
  }, [check]);

  const setUnread = useCallback((n: number) => {
    seq.current++; // 이 값보다 먼저 보낸 확인의 답은 버린다
    setUnreadState(Math.max(0, n));
  }, []);
  const refresh = useCallback(() => void check(false), [check]);

  const value = useMemo(() => ({ unread, reports, version, setUnread, refresh }), [unread, reports, version, setUnread, refresh]);
  return <AlertsContext.Provider value={value}>{children}</AlertsContext.Provider>;
}

export function useAlerts(): Alerts {
  const v = useContext(AlertsContext);
  if (!v) throw new Error('AlertsProvider 안에서만 쓸 수 있습니다');
  return v;
}
