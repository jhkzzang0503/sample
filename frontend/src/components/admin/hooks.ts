import { useEffect, useRef, useState } from 'react';
import type { AdminPage } from '@/api';

/** 한 쪽을 불러온다(deps 가 바뀌면 다시). 늦게 온 옛 응답이 새 목록을 덮지 않게 요청마다 번호를 매기고, 새로 받는 동안은 앞의 목록을 그대로 둔다. */
export function useList<T>(load: () => Promise<T>, deps: unknown[]) {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState('');
  const [tick, setTick] = useState(0);
  const seq = useRef(0);
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  useEffect(() => {
    const my = ++seq.current;
    setError('');
    load()
      .then((r) => mounted.current && my === seq.current && setData(r))
      .catch((e) => mounted.current && my === seq.current && setError(e.message));
    // eslint-disable-next-line react-hooks/exhaustive-deps -- tick · deps 가 바뀔 때만 불러온다 — load 는 부르는 쪽이 매번 새로 만든 함수라 넣으면 요청이 되풀이된다
  }, [tick, ...deps]);
  return { data, error, reload: () => setTick((t) => t + 1) };
}

/** 줄마다 처리 중인 것을 기억해 그 줄의 단추를 잠근다(빠르게 두 번 눌러도 한 번만). 처리 중인 것이 모두 끝나면 onIdle 을 한 번 부른다 — 목록을 그때 다시 받는다. */
export function useWorking(onIdle: () => void, onDone?: () => void) {
  const [working, setWorking] = useState<Set<number>>(new Set());
  const pending = useRef(0);
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  const run = async (id: number, fn: () => Promise<void>) => {
    if (working.has(id)) return;
    pending.current += 1;
    setWorking((w) => new Set(w).add(id));
    try {
      await fn();
    } finally {
      pending.current -= 1;
      if (pending.current === 0) onDone?.(); // 화면을 떠난 뒤에도 부른다 — 화면 밖(머리 · 메뉴)의 것을 다시 받을 때 (#1363)
      if (mounted.current) {
        setWorking((w) => {
          const x = new Set(w);
          x.delete(id);
          return x;
        });
        if (pending.current === 0) onIdle();
      }
    }
  };
  return { working, run };
}

/** 지우거나 처리해서 쪽이 줄어 지금 쪽이 끝을 넘으면 마지막 쪽으로 간다. */
export function useClamp(data: AdminPage<unknown> | null, page: number, setPage: (p: number) => void) {
  useEffect(() => {
    if (data && data.totalPages > 0 && page >= data.totalPages) setPage(data.totalPages - 1);
  }, [data, page, setPage]);
}
