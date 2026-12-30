import { useLayoutEffect } from 'react';
import { useLocation, useNavigationType } from 'react-router-dom';

// 화면(주소 기록 한 칸)마다 보던 세로 자리 — 뒤로 가기 때 되돌린다 (#1243). 메모리에만 두고 오래된 것부터 버린다.
const positions = new Map<string, number>();
const CAP = 60;

/**
 * 목록 화면이 쓴다 — 보던 자리를 기억해 두었다가, 뒤로(앞으로) 가기로 돌아왔을 때 목록 자료가 온 뒤(ready) 한 번 그 자리로 되돌린다.
 * 자료가 오기 전에는 화면이 짧아 되돌릴 수 없으므로 ready 를 기다린다. 새로 여는 이동(PUSH · REPLACE)은 건드리지 않는다(맨 위는 Layout 이 맡는다).
 */
export function useScrollMemory(ready: boolean) {
  const { key } = useLocation();
  const navType = useNavigationType();
  // 기억: 스크롤할 때마다 최신 값만 들고 있다가 화면을 떠날 때 적는다
  // useLayoutEffect — 화면이 바뀌는 바로 그때 리스너를 뗀다. useEffect 면 늦게 떼어, 새 화면이 짧아 0 으로 줄며 난 스크롤 알림이 자리를 덮는다(느린 기기 · #1498)
  useLayoutEffect(() => {
    let last: number | null = null; // 스크롤 · 누름이 있었을 때만 적는다 — 개발 모드의 가짜 떠남 · 다시 띄움이 적어 둔 자리를 0 으로 덮지 않게
    const onScroll = () => {
      last = window.scrollY;
    };
    // 스크롤 알림은 화면이 가려져 있으면 늦거나 오지 않을 수 있다 — 누르는 순간에도 읽어 둔다(화면을 떠나는 것은 대개 눌러서다)
    const events = ['scroll', 'pointerdown', 'click', 'keydown', 'touchend'] as const;
    for (const e of events) window.addEventListener(e, onScroll, { passive: true, capture: true });
    return () => {
      for (const e of events) window.removeEventListener(e, onScroll, { capture: true });
      if (last === null) return;
      positions.delete(key);
      positions.set(key, last);
      if (positions.size > CAP) positions.delete(positions.keys().next().value as string);
    };
  }, [key]);
  // 되돌리기: 뒤로 가기로 온 것이 아니면 하지 않는다
  useLayoutEffect(() => {
    if (!ready || navType !== 'POP') return;
    const y = positions.get(key);
    if (y !== undefined) window.scrollTo(0, y);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 뒤로 가기로 온 화면이 준비됐을 때(ready · key)만 되돌린다 — navType · positions 가 바뀌었다고 다시 되돌리지 않는다
  }, [ready, key]);
}
