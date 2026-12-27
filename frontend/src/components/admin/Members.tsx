import { useState, type FormEvent } from 'react';
import { adminMembers, setMemberSuspended, type AdminMember, type AdminPage } from '@/api';
import { cn } from '@/lib/utils';
import { useClamp, useList, useWorking } from './hooks';
import { Pager } from './Pager';
import { act, Chip, LoadError, Loading, rowCls, tableCls, td, th, theadCls, wrap } from './shared';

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
