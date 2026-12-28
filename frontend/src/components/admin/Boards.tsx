import { useEffect, useRef, useState, type FormEvent } from 'react';
import { addAdminBoard, adminBoards, ApiError, setBoardHidden, type AdminBoard } from '@/api';
import { cn } from '@/lib/utils';
import { actCell, Chip, countCell, LoadError, Loading, nameCell, nameRow, rowAct, stateCell, tableCls, td, th, theadCls, wrap } from './shared';

export function Boards({ say }: { say: (t: string) => void }) {
  const [rows, setRows] = useState<AdminBoard[] | null>(null);
  const [loadError, setLoadError] = useState('');
  const [tick, setTick] = useState(0);
  const [name, setName] = useState('');
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false); // 추가 중
  const [working, setWorking] = useState<Set<number>>(new Set()); // 숨김 · 되살림 중인 게시판 — 그동안 그 줄의 단추는 잠긴다
  const mounted = useRef(true);
  // 목록을 불러오기 시작한 뒤에 추가 · 숨김 · 되살림으로 받은 줄 — 늦게 도착한 목록 응답이 이 줄을 옛 모양으로 덮지 않게 겹쳐 쓴다
  const changed = useRef(new Map<number, AdminBoard>());

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  useEffect(() => {
    let alive = true;
    changed.current = new Map();
    setLoadError('');
    adminBoards()
      .then((r) => {
        if (!alive) return;
        // 목록은 늘 받는다(버리면 표가 안 나온다) — 그 사이 바뀐 줄만 최신 것으로 겹치고, 목록에 아직 없는 새 줄은 더한다
        const mine = changed.current;
        const merged = r.map((b) => mine.get(b.id) ?? b);
        const extra = [...mine.values()].filter((b) => !r.some((x) => x.id === b.id));
        setRows([...merged, ...extra].sort((a, b) => a.id - b.id));
      })
      .catch((e) => alive && setLoadError(e.message));
    return () => {
      alive = false;
    };
  }, [tick]);

  const replace = (b: AdminBoard) => {
    changed.current.set(b.id, b);
    setRows((rs) => (rs ? rs.map((r) => (r.id === b.id ? b : r)) : rs));
  };

  const add = async (e: FormEvent) => {
    e.preventDefault();
    if (busy) return;
    const n = name.trim();
    if (!n) return setMsg('이름을 적어 주세요');
    if (rows?.some((r) => r.name === n)) return setMsg('이미 있는 게시판이에요');
    setBusy(true);
    setMsg('');
    try {
      const b = await addAdminBoard(n);
      if (!mounted.current) return;
      changed.current.set(b.id, b);
      setRows((rs) => (rs && !rs.some((r) => r.id === b.id) ? [...rs, b] : rs));
      setName('');
      say('게시판을 만들었어요');
    } catch (err) {
      if (!mounted.current) return;
      setMsg((err as Error).message);
    } finally {
      if (mounted.current) setBusy(false);
    }
  };

  const toggle = async (r: AdminBoard) => {
    if (working.has(r.id)) return;
    setWorking((w) => new Set(w).add(r.id));
    setMsg('');
    try {
      replace(await setBoardHidden(r.id, !r.hidden));
      if (mounted.current) say(r.hidden ? '게시판을 되살렸어요' : '게시판을 숨겼어요');
    } catch (err) {
      if (!mounted.current) return;
      setMsg((err as Error).message);
      if (err instanceof ApiError && err.status === 404) setTick((t) => t + 1);
    } finally {
      if (mounted.current)
        setWorking((w) => {
          const x = new Set(w);
          x.delete(r.id);
          return x;
        });
    }
  };

  return (
    <>
      <h2 className="text-[19px] font-black">게시판</h2>
      <form onSubmit={add} className="flex flex-wrap gap-2.5">
        <div className="flex h-12 max-w-[380px] flex-[1_1_240px] items-center rounded-[14px] border-[1.5px] border-ink/[0.12] bg-surface px-3.5">
          <input
            aria-label="새 게시판 이름"
            maxLength={50}
            value={name}
            onChange={(e) => {
              setName(e.target.value);
              setMsg('');
            }}
            placeholder="새 게시판 이름"
            className="w-full bg-transparent text-[15px] outline-none max-xs:text-base"
          />
        </div>
        <button
          type="submit"
          disabled={busy}
          className="h-12 rounded-[14px] bg-[linear-gradient(135deg,#5b5bf7_0%,#a35bf7_60%,#ff6fa5_120%)] px-5 font-extrabold text-white shadow-[0_10px_24px_#5b5bf755] disabled:opacity-50"
        >
          게시판 추가
        </button>
      </form>
      {msg && (
        <span role="alert" className="text-sm font-bold text-danger">
          {msg}
        </span>
      )}
      {loadError && <LoadError message={loadError} retry={() => setTick((t) => t + 1)} />}
      {!rows && !loadError && <Loading />}
      {rows && (
        <div className={wrap}>
          <table className={tableCls}>
            <thead className={theadCls}>
              <tr>
                <th scope="col" className={cn(th, 'w-[30%]')}>
                  게시판
                </th>
                <th scope="col" className={cn(th, 'w-[14%]')}>
                  글
                </th>
                <th scope="col" className={cn(th, 'w-[28%]')}>
                  상태
                </th>
                <th scope="col" className={cn(th, 'w-[28%]')}>
                  처리
                </th>
              </tr>
            </thead>
            <tbody className="max-xs:block">
              {rows.map((r) => (
                <tr key={r.id} className={nameRow}>
                  <th scope="row" className={cn(td, 'text-left', nameCell)}>
                    <b className="max-md:wrap-anywhere max-xs:block max-xs:truncate">{r.name}</b>
                  </th>
                  <td className={cn(td, countCell)}>
                    <span aria-hidden="true" className="xs:hidden">
                      글{' '}
                    </span>
                    {r.postCount}개
                  </td>
                  <td className={cn(td, stateCell)}>
                    <Chip tone={r.hidden ? 'OFF' : 'ON'}>{r.hidden ? '숨김' : '보임'}</Chip>
                  </td>
                  <td className={cn(td, actCell)}>
                    <button className={rowAct} disabled={working.has(r.id)} onClick={() => toggle(r)}>
                      {r.hidden ? '되살리기' : '숨기기'}
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <p className="text-sm text-ink-sub">숨겨도 글은 지워지지 않고, 되살리면 그대로 다시 보여요.</p>
    </>
  );
}
