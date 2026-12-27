import { useState } from 'react';
import { adminLog, type AdminLogItem, type AdminPage } from '@/api';
import { formatDate } from '@/formatDate';
import { cn } from '@/lib/utils';
import { useClamp, useList } from './hooks';
import { Pager } from './Pager';
import { LoadError, Loading, rowCls, tableCls, td, th, theadCls, wrap } from './shared';

export function Log() {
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
