import { useState } from 'react';
import { adminLog, type AdminLogItem, type AdminPage } from '@/api';
import { formatDate } from '@/formatDate';
import { cn } from '@/lib/utils';
import { useClamp, useList } from './hooks';
import { Pager } from './Pager';
import { LoadError, Loading, rowCls, tableCls, td, th, theadCls, wrap } from './shared';

const sub = 'max-xs:min-w-0 max-xs:p-0 max-xs:text-[13px] max-xs:text-ink-sub';
const Dot = () => (
  <span aria-hidden="true" className="xs:hidden">
    {' '}
    ·
  </span>
);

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
                // 휴대폰: 첫 줄 무엇을, 둘째 줄 바뀐 것 · 누가 · 언제 — 읽어 주는 순서는 표 그대로 (#1457)
                <tr key={r.id} className={cn(rowCls, 'max-xs:flex max-xs:flex-wrap max-xs:gap-x-1 max-xs:gap-y-0.5')}>
                  <td className={cn(td, sub, 'max-xs:order-3')} title={formatDate(r.at).full}>
                    {formatDate(r.at).short}
                  </td>
                  <td className={cn(td, sub, 'max-md:wrap-anywhere max-xs:order-2')}>
                    {r.by}
                    <Dot />
                  </td>
                  <th scope="row" className={cn(td, 'text-left font-bold max-md:wrap-anywhere max-xs:w-full max-xs:p-0')}>
                    {r.what}
                  </th>
                  <td className={cn(td, sub, 'max-md:wrap-anywhere max-xs:order-1', !r.before && !r.after && 'max-xs:sr-only')}>
                    {r.before ? `${r.before} → ${r.after ?? ''}` : (r.after ?? '')}
                    {(r.before || r.after) && <Dot />}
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
