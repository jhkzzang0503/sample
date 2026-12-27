import { useEffect, useState } from 'react';
import { X } from 'lucide-react';
import type { useNewPosts } from '@/lib/newPosts';

/**
 * 새 글 알림 (#1123 · 확정 시안 Main 의 toast) — 머리 아래에 떠 있어 보던 자리가 밀리지 않는다. 누를 때까지 남고, 닫을 수 있다.
 * 화면 읽기 프로그램에는 알림이 처음 뜰 때 한 번만 알린다(30초 확인마다 · 개수가 바뀔 때 되풀이하지 않는다).
 */
export function NewPostsNotice({ news }: { news: ReturnType<typeof useNewPosts> }) {
  const { count, more, author, busy, failed } = news;
  const many = more ? `새 글 ${count}개 이상이 올라왔어요` : `새 글 ${count}개가 올라왔어요`;
  const text = count > 1 ? many : `${author}님이 새 글을 올렸어요`;
  const on = count > 0;
  const [said, setSaid] = useState('');
  useEffect(() => {
    setSaid((before) => (on ? before || text : ''));
  }, [on, text]);

  return (
    <>
      <span role="status" className="sr-only">
        {said}
      </span>
      {on && (
        <div className="pointer-events-none fixed inset-x-0 top-[72px] z-20 flex justify-center px-4 xs:top-[124px] md:top-[84px]">
          <div className="drop-in pointer-events-auto flex w-full max-w-[380px] items-center gap-2.5 rounded-2xl bg-toast/90 py-1 pl-4 pr-1 text-sm text-white shadow-[0_16px_40px_rgba(0,0,0,0.25)]">
            <span aria-hidden="true" className="size-2 shrink-0 rounded-full bg-[#36d6c3] shadow-[0_0_0_4px_rgba(54,214,195,0.25)]" />
            {failed ? (
              <span role="alert" className="min-w-0 flex-1">
                새 글을 불러오지 못했어요
              </span>
            ) : count > 1 ? (
              <span className="min-w-0 flex-1">{many}</span>
            ) : (
              <span className="flex min-w-0 flex-1">
                <b className="truncate">{author}</b>
                <span className="shrink-0">님이 새 글을 올렸어요</span>
              </span>
            )}
            <button
              type="button"
              onClick={news.open}
              aria-disabled={busy}
              className="h-11 shrink-0 rounded-xl px-3 font-extrabold underline-offset-4 hover:underline aria-disabled:opacity-60"
            >
              {failed ? '다시' : '보기'}
            </button>
            <button
              type="button"
              onClick={news.dismiss}
              aria-label="새 글 알림 닫기"
              className="inline-flex size-11 shrink-0 items-center justify-center rounded-xl hover:bg-white/10"
            >
              <X size={16} aria-hidden="true" />
            </button>
          </div>
        </div>
      )}
    </>
  );
}
