import { useEffect, useRef, useState, type FormEvent } from 'react';
import { Lock } from 'lucide-react';
import { addAdminBoard, adminBoards, ApiError, setBoardHidden, type AdminBoard } from '@/api';
import { useAuth } from '@/lib/auth';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';
import { Notice } from '@/components/Notice';

// 시안의 탭 줄 — 신고 · 회원 · 처리 기록은 뒤 이슈(신고 #1127 · 처리 기록 #1128)라 눌리지 않는다.
const TABS = ['신고', '회원', '게시판', '처리 기록'];
const th = 'bg-ink/[0.03] px-4 py-3.5 text-left text-[13px] font-bold text-ink-sub';
const td = 'border-b border-ink/[0.07] px-4 py-3.5 align-middle group-last:border-b-0';
const act =
  'h-11 whitespace-nowrap rounded-xl border-[1.5px] border-ink/[0.12] bg-white px-3.5 text-sm font-bold hover:bg-accent-soft disabled:opacity-50';

/** 관리자 화면 (#1114) — 게시판 추가 · 숨김 · 되살림. 관리자만 열리고, 막는 것은 서버다(주소로 들어온 일반 회원은 안내만 본다). */
export default function AdminPage() {
  const { member } = useAuth();
  if (!member?.admin) {
    return <Notice title="관리자만 볼 수 있어요" detail="이 화면은 관리자에게만 열려 있어요." />;
  }
  return <Boards />;
}

function Boards() {
  const [rows, setRows] = useState<AdminBoard[] | null>(null);
  const [loadError, setLoadError] = useState('');
  const [tick, setTick] = useState(0);
  const [name, setName] = useState('');
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false); // 추가 중
  const [working, setWorking] = useState<Set<number>>(new Set()); // 숨김 · 되살림 중인 게시판 — 그동안 그 줄의 단추는 잠긴다
  const [toast, setToast] = useState('');
  const timer = useRef<number>(undefined);
  const mounted = useRef(true);
  // 목록을 불러오기 시작한 뒤에 추가 · 숨김 · 되살림으로 받은 줄 — 늦게 도착한 목록 응답이 이 줄을 옛 모양으로 덮지 않게 겹쳐 쓴다
  const changed = useRef(new Map<number, AdminBoard>());

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      window.clearTimeout(timer.current);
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

  const say = (t: string) => {
    setToast(t);
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setToast(''), 2200);
  };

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
    <div className="flex flex-col gap-4">
      {toast && (
        <div role="status" className="pop pointer-events-none fixed inset-x-0 bottom-[calc(2.25rem+var(--dock))] z-50 flex justify-center px-4">
          <span className="rounded-[14px] bg-[rgba(25,31,40,0.92)] px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,.25)]">
            {toast}
          </span>
        </div>
      )}
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-[28px] font-black tracking-tight">관리자</h1>
        <span className="inline-flex items-center gap-1.5 text-sm text-ink-sub">
          <Lock size={15} aria-hidden="true" />
          관리자에게만 보이는 화면이에요
        </span>
      </div>
      <div role="group" aria-label="관리 종류" className="flex">
        <div className="inline-flex flex-wrap gap-0.5 rounded-[14px] bg-ink/5 p-1">
          {TABS.map((t) =>
            t === '게시판' ? (
              <button key={t} aria-pressed="true" className="h-11 rounded-[11px] bg-white px-4 text-sm font-extrabold shadow-sm">
                {t}
              </button>
            ) : (
              <button
                key={t}
                disabled
                title="준비 중"
                className="h-11 cursor-not-allowed rounded-[11px] px-4 text-sm text-ink-mute/70"
              >
                {t}
              </button>
            ),
          )}
        </div>
      </div>

      <section className="glass-card flex flex-col gap-4 px-[18px] py-6 xs:px-[26px]">
        <h2 className="text-[19px] font-black">게시판</h2>
        <form onSubmit={add} className="flex flex-wrap gap-2.5">
          <div className="flex h-12 max-w-[380px] flex-[1_1_240px] items-center rounded-[14px] border-[1.5px] border-ink/[0.12] bg-white px-3.5">
            <input
              aria-label="새 게시판 이름"
              maxLength={50}
              value={name}
              onChange={(e) => {
                setName(e.target.value);
                setMsg('');
              }}
              placeholder="새 게시판 이름"
              className="w-full bg-transparent text-[15px] outline-none"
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
        {loadError && (
          <div className="flex flex-wrap items-center gap-3 rounded-xl bg-red-50 px-4 py-3 text-danger">
            <span className="min-w-0 flex-1 break-words">{loadError}</span>
            <Button variant="outline" size="sm" onClick={() => setTick((t) => t + 1)}>
              다시 시도
            </Button>
          </div>
        )}
        {rows && (
          <div className="overflow-x-auto rounded-[18px] border border-ink/[0.07] bg-white">
            <table className="w-full min-w-[720px] border-separate border-spacing-0 text-[15px]">
              <thead>
                <tr>
                  <th scope="col" className={cn(th, 'w-[30%]')}>게시판</th>
                  <th scope="col" className={cn(th, 'w-[14%]')}>글</th>
                  <th scope="col" className={cn(th, 'w-[28%]')}>상태</th>
                  <th scope="col" className={cn(th, 'w-[28%]')}>처리</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((r) => (
                  <tr key={r.id} className="group row">
                    <th scope="row" className={cn(td, 'text-left')}>
                      <b>{r.name}</b>
                    </th>
                    <td className={td}>{r.postCount}개</td>
                    <td className={td}>
                      <span
                        className={cn(
                          'inline-block whitespace-nowrap rounded-[9px] px-2.5 py-1 text-[13px] font-extrabold',
                          r.hidden ? 'bg-ink/[0.07] text-ink-sub' : 'bg-[#e5fbf1] text-[#0b7a54]',
                        )}
                      >
                        {r.hidden ? '숨김' : '보임'}
                      </span>
                    </td>
                    <td className={td}>
                      <button className={act} disabled={working.has(r.id)} onClick={() => toggle(r)}>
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
      </section>
    </div>
  );
}
