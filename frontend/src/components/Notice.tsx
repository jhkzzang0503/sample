import { Link } from 'react-router-dom';
import { Card } from '@/components/ui/card';
import { Button } from '@/components/ui/button';

/** 글이 없거나 불러오지 못했을 때 — 목록으로 가는 길을 항상 함께 보인다. */
export function Notice({ title, detail, back = '/boards', onRetry, heading }: { title: string; detail?: string; back?: string; onRetry?: () => void; heading?: boolean }) {
  const Title = heading ? 'h1' : 'p'; // 화면의 큰 제목이 따로 없는 곳(없는 주소)만 h1 — 모양은 같다 (#1354)
  return (
    <Card className="flex flex-col items-center gap-3 px-6 py-12 text-center">
      <Title className="text-lg font-extrabold">{title}</Title>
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
