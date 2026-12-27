import { Link } from 'react-router-dom';
import { Card } from '@/components/ui/card';
import { Button } from '@/components/ui/button';

/** 글이 없거나 불러오지 못했을 때 — 목록으로 가는 길을 항상 함께 보인다. */
export function Notice({ title, detail, back = '/boards', onRetry }: { title: string; detail?: string; back?: string; onRetry?: () => void }) {
  return (
    <Card className="flex flex-col items-center gap-3 px-6 py-12 text-center">
      <p className="text-lg font-extrabold">{title}</p>
      {detail && <p className="text-sm text-ink-mute">{detail}</p>}
      {onRetry && (
        <Button type="button" onClick={onRetry}>
          다시 시도
        </Button>
      )}
      <Button asChild variant="outline">
        <Link to={back}>목록으로</Link>
      </Button>
    </Card>
  );
}
