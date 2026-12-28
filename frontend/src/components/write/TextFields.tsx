import { CONTENT_MAX, TITLE_MAX, contentLeft, countChars, cutChars, cutContent } from '@/lib/text';
import { cn } from '@/lib/utils';

const box = 'rounded-2xl border-[1.5px] bg-surface transition-colors';
const lineOf = (bad: boolean) => (bad ? 'border-[#f04452]' : 'border-ink/12 focus-within:border-accent');

type Form = { title: string; content: string };
type Props = {
  form: Form;
  onChange: (form: Form) => void;
  /** 「올리기」를 눌러 본 뒤인가 — 그때부터 빈 칸을 알린다 */
  tried: boolean;
  noTitle: boolean;
  noContent: boolean;
};

/** 글쓰기의 제목 · 내용 칸 */
export function TextFields({ form, onChange, tried, noTitle, noContent }: Props) {
  const titleCount = countChars(form.title);
  const contentCount = CONTENT_MAX - contentLeft(form.content);

  return (
    <>
      <div className="flex flex-col gap-2">
        <div className="flex justify-between text-sm">
          <label htmlFor="w-title" className="font-bold">
            제목
          </label>
          <span className={titleCount >= TITLE_MAX ? 'text-bad' : 'text-ink-soft'}>
            {titleCount} / {TITLE_MAX}
          </span>
        </div>
        <div className={cn(box, 'flex h-[54px] items-center px-4', lineOf(tried && noTitle))}>
          <input
            id="w-title"
            value={form.title}
            onChange={(e) => onChange({ ...form, title: cutChars(e.target.value, TITLE_MAX) })}
            placeholder="한눈에 알 수 있게 적어 주세요"
            aria-invalid={tried && noTitle}
            className="w-full bg-transparent text-lg font-bold outline-none placeholder:font-medium placeholder:text-ink-mute"
          />
        </div>
        {tried && noTitle && (
          <span role="alert" className="text-[13px] font-bold text-bad">
            제목을 적어 주세요
          </span>
        )}
      </div>

      <div className="flex flex-col gap-2">
        <div className="flex justify-between text-sm">
          <label htmlFor="w-text" className="font-bold">
            내용
          </label>
          <span className="text-ink-soft">
            {contentCount.toLocaleString('ko-KR')} / {CONTENT_MAX.toLocaleString('ko-KR')}
          </span>
        </div>
        <div className={cn(box, 'p-4', lineOf(tried && noContent))}>
          <textarea
            id="w-text"
            rows={11}
            value={form.content}
            onChange={(e) => onChange({ ...form, content: cutContent(e.target.value) })}
            placeholder="동료에게 말하듯 편하게 적어 주세요"
            aria-invalid={tried && noContent}
            className="block w-full resize-y bg-transparent text-base leading-[1.75] outline-none placeholder:text-ink-mute"
          />
        </div>
        {tried && noContent && (
          <span role="alert" className="text-[13px] font-bold text-bad">
            내용을 적어 주세요
          </span>
        )}
      </div>
    </>
  );
}
