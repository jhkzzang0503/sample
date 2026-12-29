import { boardTone } from '@/lib/board';
import { clip } from '@/lib/text';
import { useAuth } from '@/lib/auth';
import { Avatar } from '@/components/Avatar';

/** 글쓰기 옆의 「목록에서는 이렇게 보여요」 */
export function PostPreview({ form, boardName, photoCount }: { form: { title: string; content: string }; boardName: string; photoCount: number }) {
  const { member } = useAuth();
  return (
    <aside className="flex w-full min-w-0 flex-col gap-4 lg:w-auto lg:max-w-[330px] lg:flex-[1_1_280px]">
      <h2 className="mx-1 mt-1 text-[15px] font-extrabold">목록에서는 이렇게 보여요</h2>
      <div className="glass-card flex min-w-0 flex-col gap-2.5 p-5">
        <div className="flex items-center gap-2 text-[13px]">
          <Avatar name={member?.nickname ?? '?'} photo={member?.photo} className="size-8 text-sm" />
          <b className="min-w-0 truncate">{member?.nickname}</b>
          <span className="shrink-0 text-ink-soft">· 방금</span>
          {boardName && (
            <span className="ml-auto shrink-0 rounded-[9px] px-[9px] py-1 text-xs font-extrabold" style={boardTone(boardName)}>
              {boardName}
            </span>
          )}
        </div>
        <b className="break-words text-[17px] leading-snug [overflow-wrap:anywhere]">{clip(form.title.trim() || '제목이 여기에 보여요', 60)}</b>
        <span className="text-sm leading-relaxed text-ink-sub [overflow-wrap:anywhere]">{clip(form.content.trim() || '내용 앞부분이 여기에 보여요', 90)}</span>
        {photoCount > 0 && (
          <span className="inline-flex items-center gap-1.5 text-[13px] font-bold text-good">
            <svg aria-hidden="true" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
              <rect x="3" y="5" width="18" height="14" rx="3" />
              <circle cx="9" cy="10" r="1.6" />
              <path d="M21 16l-5-5-8 8" />
            </svg>
            사진 {photoCount}장
          </span>
        )}
      </div>
      <p className="mx-1 text-[13px] leading-relaxed text-ink-sub">이름은 닉네임으로 저절로 들어가요. 올린 글은 나만 고치거나 지울 수 있어요.</p>
    </aside>
  );
}
