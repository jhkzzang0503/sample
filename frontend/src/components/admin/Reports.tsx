import { useState } from 'react';
import { Link } from 'react-router-dom';
import { adminReports, setReportStatus, type AdminReport, type AdminReportPage, type ReportStatus } from '@/api';
import { useAlerts } from '@/lib/alerts';
import { formatAgo } from '@/formatDate';
import { cn } from '@/lib/utils';
import { useClamp, useList, useWorking } from './hooks';
import { Pager } from './Pager';
import { act, Chip, LoadError, Loading, rowCls, tableCls, td, th, theadCls, wrap } from './shared';

const STATUS_LABEL: Record<ReportStatus, string> = { WAIT: '기다림', HIDE: '숨김', PASS: '문제없음' };

export function Reports({ say }: { say: (t: string) => void }) {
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
