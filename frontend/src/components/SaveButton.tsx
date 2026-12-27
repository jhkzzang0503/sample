import { useEffect, useRef, useState } from 'react';
import { Bookmark } from 'lucide-react';
import { getPost, savePost, TimeoutError, unsavePost } from '@/api';
import { cn } from '@/lib/utils';

/**
 * 글 저장 단추 (#1126) — 확정 시안의 글 상세 머리 북마크. 누르면 바로 바뀌어 보이고(저장 · 저장 취소),
 * 서버 요청이 실패하면 서버가 아는 마지막 상태로 되돌리고 안내를 띄운다.
 * 빠르게 여러 번 눌러도 요청은 한 번에 하나씩 나가고, 마지막에 누른 상태로 끝난다(중간 누름은 건너뛴다).
 * 글이 바뀌면 부르는 쪽이 key 로 새로 만든다.
 */
export function SaveButton({ postId, initial, className, onNotice }: { postId: number; initial: boolean; className?: string; onNotice: (text: string) => void }) {
  const [saved, setSaved] = useState(initial);
  const confirmed = useRef(initial); // 서버가 아는 상태
  const want = useRef(initial); // 마지막에 누른 상태
  const running = useRef(false);
  const mounted = useRef(true);
  const notice = useRef(onNotice);
  notice.current = onNotice;

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  const run = async () => {
    if (running.current) return;
    running.current = true;
    try {
      while (want.current !== confirmed.current) {
        const target = want.current;
        try {
          await (target ? savePost(postId) : unsavePost(postId));
          confirmed.current = target;
          if (want.current === target && mounted.current) notice.current(target ? '저장한 글에 담았어요' : '저장을 취소했어요');
        } catch (e) {
          // 시간 안에 응답이 없었다 — 저장됐는지 모른다. 서버의 지금 상태를 다시 읽어 맞춘다 (#1243)
          if (e instanceof TimeoutError) {
            try {
              confirmed.current = (await getPost(postId, false)).saved ?? confirmed.current;
            } catch {
              // 다시 읽지도 못했다 — 아는 마지막 상태로 되돌린다
            }
          }
          want.current = confirmed.current;
          if (mounted.current) {
            setSaved(confirmed.current);
            notice.current(`${target ? '저장' : '저장 취소'}하지 못했어요 — ${e instanceof Error ? e.message : '잠시 뒤 다시 해 주세요'}`);
          }
        }
      }
    } finally {
      running.current = false;
    }
  };

  const toggle = () => {
    want.current = !want.current;
    setSaved(want.current);
    void run();
  };

  return (
    <button
      type="button"
      onClick={toggle}
      aria-pressed={saved}
      aria-label={saved ? '저장 취소' : '저장'}
      className={cn('inline-flex size-11 items-center justify-center rounded-[14px]', saved ? 'bg-accent/15 text-accent-text' : 'bg-ink/5 hover:bg-ink/10', className)}
    >
      <Bookmark size={20} strokeWidth={2.2} fill={saved ? 'currentColor' : 'none'} aria-hidden="true" />
    </button>
  );
}
