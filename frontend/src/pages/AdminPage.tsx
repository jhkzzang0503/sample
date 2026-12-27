import { useCallback, useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { Lock } from 'lucide-react';
import {
  addAdminBoard,
  adminBoards,
  adminLog,
  adminMembers,
  adminReports,
  ApiError,
  setBoardHidden,
  setMemberSuspended,
  setReportStatus,
  type AdminBoard,
  type AdminLogItem,
  type AdminMember,
  type AdminReport,
  type AdminPage,
  type AdminReportPage,
  type ReportStatus,
} from '@/api';
import { useAlerts } from '@/lib/alerts';
import { useAuth } from '@/lib/auth';
import { formatAgo, formatDate } from '@/formatDate';
import { cn } from '@/lib/utils';
import { pageItems } from '@/lib/text';
import { Button } from '@/components/ui/button';
import { Notice } from '@/components/Notice';

// 시안의 탭 줄 — 신고 · 회원 · 게시판 · 처리 기록 (#1128 에서 모두 열렸다)
const TABS = ['신고', '회원', '게시판', '처리 기록'] as const;
type Tab = (typeof TABS)[number];

// 표 — 휴대폰(560px 미만)에서는 줄마다 카드로 쌓아 처리 단추가 화면 밖에 있지 않게 한다 (#1128). 넓은 화면은 시안의 표 그대로.
const tableCls = 'w-full border-separate border-spacing-0 text-[15px] xs:min-w-[720px] max-xs:block';
const theadCls = 'max-xs:sr-only';
const th = 'bg-ink/[0.03] px-4 py-3.5 text-left text-[13px] font-bold text-ink-sub';
const rowCls = 'group row max-xs:block max-xs:border-b max-xs:border-ink/[0.07] max-xs:px-4 max-xs:py-3 max-xs:last:border-b-0';
const td = 'border-b border-ink/[0.07] px-4 py-3.5 align-middle group-last:border-b-0 max-xs:block max-xs:border-b-0 max-xs:px-0 max-xs:py-1.5';
const act = 'h-11 whitespace-nowrap rounded-xl border-[1.5px] border-ink/[0.12] bg-surface px-3.5 text-sm font-bold hover:bg-accent-soft disabled:opacity-50';
const wrap = 'overflow-x-auto rounded-[18px] border border-ink/[0.07] bg-surface';

const CHIP: Record<string, string> = {
  WAIT: 'bg-[#fff4d6] text-[#8a5a00]',
  HIDE: 'bg-[#ffeef0] text-[#b4232f]',
  PASS: 'bg-[#e5fbf1] text-[#0b7a54]',
  ON: 'bg-[#e5fbf1] text-[#0b7a54]',
  OFF: 'bg-ink/[0.07] text-ink-sub',
};
const STATUS_LABEL: Record<ReportStatus, string> = { WAIT: '기다림', HIDE: '숨김', PASS: '문제없음' };

function Chip({ tone, children }: { tone: string; children: ReactNode }) {
  return <span className={cn('inline-block whitespace-nowrap rounded-[9px] px-2.5 py-1 text-[13px] font-extrabold', CHIP[tone])}>{children}</span>;
}

/** 관리자 화면 (#1114 · #1128) — 신고 처리 · 회원 이용 정지 · 게시판 · 처리 기록. 관리자만 열리고, 막는 것은 서버다(주소로 들어온 일반 회원은 안내만 본다). */
export default function AdminPage() {
  const { member } = useAuth();
  if (!member?.admin) {
    return <Notice title="관리자만 볼 수 있어요" detail="이 화면은 관리자에게만 열려 있어요." />;
  }
  return <Admin />;
}

function Admin() {
  const [tab, setTab] = useState<Tab>('신고');
  const [toast, setToast] = useState('');
  const timer = useRef<number>(undefined);
  useEffect(() => () => window.clearTimeout(timer.current), []);
  const say = useCallback((t: string) => {
    setToast(t);
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setToast(''), 2200);
  }, []);

  return (
    <div className="flex flex-col gap-4">
      {toast && (
        <div role="status" className="pop pointer-events-none fixed inset-x-0 bottom-[calc(2.25rem+var(--dock))] z-50 flex justify-center px-4">
          <span className="rounded-[14px] bg-toast/92 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,.25)]">{toast}</span>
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
          {TABS.map((t) => (
            <button
              key={t}
              type="button"
              aria-pressed={tab === t}
              onClick={() => setTab(t)}
              className={cn('h-11 rounded-[11px] px-4 text-sm', tab === t ? 'bg-raised font-extrabold shadow-sm' : 'text-ink-sub')}
            >
              {t}
            </button>
          ))}
        </div>
      </div>
      <section className="glass-card flex flex-col gap-4 px-[18px] py-6 xs:px-[26px]">
        {tab === '신고' && <Reports say={say} />}
        {tab === '회원' && <Members say={say} />}
        {tab === '게시판' && <Boards say={say} />}
        {tab === '처리 기록' && <Log />}
      </section>
    </div>
  );
}

const Loading = () => <p className="text-sm text-ink-mute">불러오는 중…</p>;

function LoadError({ message, retry }: { message: string; retry: () => void }) {
  return (
    <div className="flex flex-wrap items-center gap-3 rounded-xl bg-danger-soft px-4 py-3 text-danger">
      <span className="min-w-0 flex-1 break-words">{message}</span>
      <Button variant="outline" size="sm" onClick={retry}>
        다시 시도
      </Button>
    </div>
  );
}

/** 한 쪽을 불러온다(deps 가 바뀌면 다시). 늦게 온 옛 응답이 새 목록을 덮지 않게 요청마다 번호를 매기고, 새로 받는 동안은 앞의 목록을 그대로 둔다. */
function useList<T>(load: () => Promise<T>, deps: unknown[]) {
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
function useWorking(onIdle: () => void, onDone?: () => void) {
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
function useClamp(data: AdminPage<unknown> | null, page: number, setPage: (p: number) => void) {
  useEffect(() => {
    if (data && data.totalPages > 0 && page >= data.totalPages) setPage(data.totalPages - 1);
  }, [data, page, setPage]);
}

const pg = 'inline-flex h-11 min-w-11 items-center justify-center rounded-xl px-2';

/** 쪽 넘기기 — 글 목록과 같은 모양. 한 쪽뿐이면 보이지 않는다. */
function Pager({ page, totalPages, go }: { page: number; totalPages: number; go: (p: number) => void }) {
  if (totalPages <= 1) return null;
  return (
    <nav aria-label="쪽" className="flex flex-wrap items-center justify-center gap-1.5 text-sm">
      <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page === 0} onClick={() => go(page - 1)}>
        이전
      </button>
      {pageItems(page, totalPages).map((it, i) =>
        it === '…' ? (
          <span key={`gap${i}`} className="px-1 text-ink-mute">
            …
          </span>
        ) : (
          <button
            key={it}
            type="button"
            className={cn(pg, it === page ? 'pointer-events-none bg-ink font-extrabold text-on-ink' : 'bg-surface/70')}
            aria-current={it === page ? 'page' : undefined}
            onClick={() => go(it)}
          >
            {it + 1}
          </button>
        ),
      )}
      <button type="button" className={cn(pg, 'text-ink-mute disabled:opacity-40')} disabled={page >= totalPages - 1} onClick={() => go(page + 1)}>
        다음
      </button>
    </nav>
  );
}

function Reports({ say }: { say: (t: string) => void }) {
  const [page, setPage] = useState(0);
  const { data, error, reload } = useList<AdminReportPage>(() => adminReports(page), [page]);
  const { refresh } = useAlerts();
  // 메뉴의 신고 수도 30초를 기다리지 않고 다시 받는다 — 답이 오기 전에 화면을 떠났어도 (#1363)
  const { working, run } = useWorking(reload, refresh); // 처리가 모두 끝나면 한 번 다시 받는다 — 앞 줄이 옛 상태로 남지 않고, 그사이 다른 관리자가 처리한 것도 보인다
  const [msg, setMsg] = useState('');
  useClamp(data, page, setPage);

  const change = (r: AdminReport, to: ReportStatus, done: string) =>
    run(r.id, async () => {
      setMsg('');
      try {
        await setReportStatus(r.id, to);
        say(done);
      } catch (err) {
        setMsg((err as Error).message);
      }
    });

  const noun = (r: AdminReport) => (r.kind === 'POST' ? '글' : '댓글');
  return (
    <>
      {/* 받기 전 · 실패 때는 숫자를 말하지 않는다 — 0건으로 읽히지 않게 (#1287) */}
      <h2 className="text-[19px] font-black">처리할 신고{data ? ` ${data.open}건` : ''}</h2>
      {msg && (
        <span role="alert" className="text-sm font-bold text-danger">
          {msg}
        </span>
      )}
      {error && <LoadError message={error} retry={reload} />}
      {!data && !error && <Loading />}
      {data && data.content.length === 0 && <p className="text-sm text-ink-sub">들어온 신고가 없어요.</p>}
      {data && data.content.length > 0 && (
        <div className={wrap}>
          <table className={tableCls}>
            <thead className={theadCls}>
              <tr>
                <th scope="col" className={cn(th, 'w-[38%]')}>
                  신고된 글 · 댓글
                </th>
                <th scope="col" className={cn(th, 'w-[20%]')}>
                  사유
                </th>
                <th scope="col" className={cn(th, 'w-[14%]')}>
                  상태
                </th>
                <th scope="col" className={cn(th, 'w-[28%]')}>
                  처리
                </th>
              </tr>
            </thead>
            <tbody className="max-xs:block">
              {data.content.map((r) => {
                const head = (
                  <>
                    <b className="break-words">{r.title}</b>
                    <span className="text-[13px] text-ink-sub">
                      {noun(r)} · {r.author || '알 수 없음'} · {formatAgo(r.createdAt)}
                      {!r.available && ' · 쓴 사람이 지웠어요'}
                    </span>
                    {r.kind === 'COMMENT' && r.context && <span className="text-[13px] text-ink-mute">「{r.context}」의 댓글</span>}
                    {r.kind === 'POST' && r.content && <span className="line-clamp-2 break-words text-[13px] text-ink-mute">{r.content}</span>}
                  </>
                );
                return (
                  <tr key={r.id} className={rowCls}>
                    <th scope="row" className={cn(td, 'text-left font-normal')}>
                      {r.postId !== null ? (
                        <Link to={`/posts/${r.postId}`} className="flex flex-col gap-[3px]">
                          {head}
                        </Link>
                      ) : (
                        <div className="flex flex-col gap-[3px]">{head}</div>
                      )}
                    </th>
                    <td className={td}>
                      {r.reason}
                      {r.detail && <span className="mt-0.5 block break-words text-[13px] text-ink-sub">{r.detail}</span>}
                    </td>
                    <td className={td}>
                      <Chip tone={r.status}>{STATUS_LABEL[r.status]}</Chip>
                    </td>
                    <td className={td}>
                      <div className="flex flex-wrap gap-2">
                        {r.status === 'WAIT' && (
                          <>
                            <button
                              className={act}
                              disabled={working.has(r.id) || !r.available}
                              title={r.available ? undefined : '이미 지워져 숨길 수 없어요'}
                              onClick={() => change(r, 'HIDE', `${noun(r)}을 숨겼어요`)}
                            >
                              숨기기
                            </button>
                            <button className={act} disabled={working.has(r.id)} onClick={() => change(r, 'PASS', '문제없음으로 처리했어요')}>
                              문제없음
                            </button>
                          </>
                        )}
                        {r.status === 'HIDE' && (
                          <button className={act} disabled={working.has(r.id)} onClick={() => change(r, 'WAIT', '다시 보이게 했어요')}>
                            숨김 풀기
                          </button>
                        )}
                        {r.status === 'PASS' && (
                          <button className={act} disabled={working.has(r.id)} onClick={() => change(r, 'WAIT', '다시 처리할 신고로 돌렸어요')}>
                            다시 처리
                          </button>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
      {data && <Pager page={page} totalPages={data.totalPages} go={setPage} />}
    </>
  );
}

function Members({ say }: { say: (t: string) => void }) {
  const [page, setPage] = useState(0);
  const [input, setInput] = useState(''); // 입력 중인 검색어
  const [q, setQ] = useState(''); // 찾은 검색어
  // 받은 자료가 어느 검색어의 답인지 함께 둔다 — 새 말의 답이 오기 전에 앞 답으로 「그 닉네임은 없다」고 하지 않게 (#1287)
  const { data, error, reload } = useList<AdminPage<AdminMember> & { q: string }>(() => adminMembers(page, q).then((r) => ({ ...r, q })), [page, q]);
  const none = data !== null && data.content.length === 0;
  const { working, run } = useWorking(reload);
  const [msg, setMsg] = useState('');
  useClamp(data, page, setPage);

  const search = (e: FormEvent) => {
    e.preventDefault();
    setPage(0);
    setQ(input.trim());
  };

  const toggle = (m: AdminMember) =>
    run(m.id, async () => {
      setMsg('');
      try {
        await setMemberSuspended(m.id, !m.suspended);
        say(m.suspended ? '정지를 풀었어요' : '이용을 정지했어요');
      } catch (err) {
        setMsg((err as Error).message);
      }
    });

  return (
    <>
      <h2 className="text-[19px] font-black">회원</h2>
      <p className="-mt-2 text-sm text-ink-sub">정지하면 풀어 줄 때까지 로그인할 수 없어요. 이미 로그인한 화면도 막혀요.</p>
      {msg && (
        <span role="alert" className="text-sm font-bold text-danger">
          {msg}
        </span>
      )}
      <form onSubmit={search} role="search" className="flex gap-2">
        <input
          type="search"
          value={input}
          maxLength={20}
          onChange={(e) => setInput(e.target.value)}
          placeholder="닉네임으로 찾기"
          aria-label="닉네임으로 찾기"
          className="h-11 min-w-0 flex-1 rounded-xl border-[1.5px] border-ink/[0.12] bg-surface px-3.5 text-[15px] max-xs:text-base"
        />
        <button type="submit" className={act}>
          찾기
        </button>
      </form>
      {error && <LoadError message={error} retry={reload} />}
      {!error && (!data || (none && data.q !== q)) && <Loading />}
      {!error && none && data.q === q && <p className="text-sm text-ink-sub">{q ? `「${q}」 닉네임의 회원이 없어요.` : '회원이 없어요.'}</p>}
      {data && data.content.length > 0 && (
        <div className={wrap}>
          <table className={tableCls}>
            <thead className={theadCls}>
              <tr>
                <th scope="col" className={cn(th, 'w-[34%]')}>
                  닉네임
                </th>
                <th scope="col" className={cn(th, 'w-[18%]')}>
                  받은 신고
                </th>
                <th scope="col" className={cn(th, 'w-[20%]')}>
                  상태
                </th>
                <th scope="col" className={cn(th, 'w-[28%]')}>
                  처리
                </th>
              </tr>
            </thead>
            <tbody className="max-xs:block">
              {data.content.map((m) => (
                <tr key={m.id} className={rowCls}>
                  <th scope="row" className={cn(td, 'text-left')}>
                    <b className="break-words">{m.me ? `${m.nickname} (나 · 관리자)` : m.admin ? `${m.nickname} (관리자)` : m.nickname}</b>
                  </th>
                  <td className={td}>{m.reportCount}건</td>
                  <td className={td}>
                    <Chip tone={m.suspended ? 'HIDE' : 'ON'}>{m.suspended ? '정지' : '이용 중'}</Chip>
                  </td>
                  <td className={td}>
                    {(m.me || m.admin) && !m.suspended ? (
                      <span className="text-sm text-ink-sub">{m.me ? '나는 정지할 수 없어요' : '관리자는 정지할 수 없어요'}</span>
                    ) : (
                      <button className={act} disabled={working.has(m.id)} onClick={() => toggle(m)}>
                        {m.suspended ? '정지 풀기' : '이용 정지'}
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {data && <Pager page={page} totalPages={data.totalPages} go={setPage} />}
    </>
  );
}

function Log() {
  const [page, setPage] = useState(0);
  const { data, error, reload } = useList<AdminPage<AdminLogItem>>(() => adminLog(page), [page]);
  useClamp(data, page, setPage);
  return (
    <>
      <h2 className="text-[19px] font-black">처리 기록</h2>
      {error && <LoadError message={error} retry={reload} />}
      {!data && !error && <Loading />}
      {data && data.content.length === 0 && <p className="text-sm text-ink-sub">아직 처리한 기록이 없어요.</p>}
      {data && data.content.length > 0 && (
        <div className={wrap}>
          <table className={tableCls}>
            <thead className={theadCls}>
              <tr>
                <th scope="col" className={cn(th, 'w-[18%]')}>
                  언제
                </th>
                <th scope="col" className={cn(th, 'w-[16%]')}>
                  누가
                </th>
                <th scope="col" className={cn(th, 'w-[40%]')}>
                  무엇을
                </th>
                <th scope="col" className={cn(th, 'w-[26%]')}>
                  바뀐 것
                </th>
              </tr>
            </thead>
            <tbody className="max-xs:block">
              {data.content.map((r) => (
                <tr key={r.id} className={rowCls}>
                  <td className={td} title={formatDate(r.at).full}>
                    {formatDate(r.at).short}
                  </td>
                  <td className={td}>{r.by}</td>
                  <th scope="row" className={cn(td, 'text-left font-bold')}>
                    {r.what}
                  </th>
                  <td className={td}>{r.before ? `${r.before} → ${r.after ?? ''}` : (r.after ?? '')}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {data && <Pager page={page} totalPages={data.totalPages} go={setPage} />}
    </>
  );
}

function Boards({ say }: { say: (t: string) => void }) {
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
                <tr key={r.id} className={rowCls}>
                  <th scope="row" className={cn(td, 'text-left')}>
                    <b>{r.name}</b>
                  </th>
                  <td className={td}>{r.postCount}개</td>
                  <td className={td}>
                    <Chip tone={r.hidden ? 'OFF' : 'ON'}>{r.hidden ? '숨김' : '보임'}</Chip>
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
    </>
  );
}
