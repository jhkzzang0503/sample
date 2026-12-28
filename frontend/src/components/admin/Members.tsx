import { useState, type FormEvent } from 'react';
import { adminMembers, setMemberSuspended, type AdminMember, type AdminPage } from '@/api';
import { cn } from '@/lib/utils';
import { useClamp, useList, useWorking } from './hooks';
import { Pager } from './Pager';
import { act, actCell, Chip, countCell, LoadError, Loading, nameCell, nameRow, rowAct, stateCell, tableCls, td, th, theadCls, wrap } from './shared';

export function Members({ say }: { say: (t: string) => void }) {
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
              {data.content.map((m) => {
                const role = m.me ? '나 · 관리자' : m.admin ? '관리자' : '';
                const locked = role !== '' && !m.suspended; // 정지할 수 없는 줄
                // 표지와 「정지」 상태가 함께면 좁은 폭에서 자리가 모자란다 — 휴대폰에서는 상태를 셋째 줄로 (#1457)
                const both = role !== '' && m.suspended;
                return (
                  <tr key={m.id} className={nameRow}>
                    <th scope="row" className={cn(td, 'text-left', nameCell, locked && 'max-xs:col-span-4', both && 'max-xs:col-span-3')}>
                      <span className={cn('max-xs:flex max-xs:items-center max-xs:gap-1.5', both && 'max-xs:flex-wrap')}>
                        <b className="break-words max-xs:relative max-xs:min-w-0 max-xs:truncate">
                          {m.nickname}
                          {/* 휴대폰에서는 괄호 대신 옆의 표지로 보인다 — 읽어 주는 말은 그대로 (#1457) */}
                          {role && <span className="max-xs:sr-only"> ({role})</span>}
                        </b>
                        {role && (
                          <span
                            aria-hidden="true"
                            className="shrink-0 whitespace-nowrap rounded-[9px] bg-accent-soft px-2.5 py-1 text-[13px] font-extrabold text-accent-deep xs:hidden"
                          >
                            {role}
                          </span>
                        )}
                      </span>
                    </th>
                    <td className={cn(td, countCell)}>
                      {/* 휴대폰은 표 머리가 안 보여 수의 이름을 붙인다. 읽어 주는 쪽은 표 머리를 읽으므로 감춘다 (#1457) */}
                      <span aria-hidden="true" className="xs:hidden">
                        받은 신고{' '}
                      </span>
                      {m.reportCount}건
                    </td>
                    <td className={cn(td, stateCell, locked && 'max-xs:sr-only', both && 'max-xs:col-start-1 max-xs:row-start-3 max-xs:justify-self-start')}>
                      <Chip tone={m.suspended ? 'HIDE' : 'ON'}>{m.suspended ? '정지' : '이용 중'}</Chip>
                    </td>
                    <td className={cn(td, actCell, locked && 'max-xs:sr-only')}>
                      {locked ? (
                        <span className="text-sm text-ink-sub">{m.me ? '나는 정지할 수 없어요' : '관리자는 정지할 수 없어요'}</span>
                      ) : (
                        <button className={rowAct} disabled={working.has(m.id)} onClick={() => toggle(m)}>
                          {m.suspended ? (
                            '정지 풀기'
                          ) : (
                            <>
                              {/* 휴대폰은 「정지」만 보인다 — 읽어 주는 이름은 「이용 정지」 그대로 (#1457) */}
                              <span className="max-xs:sr-only">이용 </span>정지
                            </>
                          )}
                        </button>
                      )}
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
