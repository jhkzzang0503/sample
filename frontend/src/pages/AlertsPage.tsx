import { useCallback, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Bell } from 'lucide-react';
import { ApiError, listAlerts, readAlert, readAllAlerts, type Alert } from '@/api';
import { formatAgo, formatDate, formatLong, seoulDay } from '@/formatDate';
import { countLabel, useAlerts } from '@/lib/alerts';
import { Avatar } from '@/components/Avatar';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';
import { useScrollMemory } from '@/lib/scroll';

// 시안 「알림」의 하트 · 말풍선 모양
const HEART = 'M12 20s-7-4.4-9-8.6C1.6 8.3 3.6 5 7 5c2 0 3.6 1 5 2.6C13.4 6 15 5 17 5c3.4 0 5.4 3.3 4 6.4C19 15.6 12 20 12 20z';
const BUBBLE = 'M4 5h16v11H10l-5 4v-4H4z';

const WHAT: Record<string, string> = {
  COMMENT: '님이 내 글에 댓글을 남겼어요',
  REPLY: '님이 내 댓글에 답글을 남겼어요',
  LIKE: '님이 내 글에 공감했어요',
  COMMENT_LIKE: '님이 내 댓글에 공감했어요',
};

/** 시안의 시각 — 방금 · n분 전 · n시간 전 · 어제 · 12월 20일 (올해가 아니면 연도도). */
function alertTime(iso: string): string {
  const ago = formatAgo(iso);
  if (ago === '방금' || ago.endsWith('전')) return ago;
  if (formatDate(iso).short.startsWith('어제')) return '어제';
  return formatLong(iso).replace(/ \d{1,2}:\d{2}$/, '');
}

function isToday(iso: string, now = new Date()): boolean {
  return iso.slice(0, 10) === seoulDay(now);
}

type Filter = '전체' | '안 읽음';
const FILTERS: Filter[] = ['전체', '안 읽음'];

/** 알림 — 확정 시안의 「알림」 (#1120). 내 글 · 내 댓글에 댓글 · 답글 · 공감이 달린 것을 최근 100건까지. 눌러서 그 글로 가면 읽음이 된다. */
export default function AlertsPage() {
  const nav = useNavigate();
  const { unread, version, setUnread, refresh } = useAlerts();
  const [items, setItems] = useState<Alert[] | null>(null);
  const [error, setError] = useState('');
  const [filter, setFilter] = useState<Filter>('전체');
  const [busy, setBusy] = useState(false);
  const loaded = useRef(false);
  const started = useRef(false);
  const seq = useRef(0);
  const alive = useRef(true);

  useEffect(() => {
    alive.current = true;
    return () => {
      alive.current = false;
    };
  }, []);

  const load = useCallback(
    (background: boolean) => {
      const mine = ++seq.current;
      listAlerts(background)
        .then((r) => {
          if (!alive.current || mine !== seq.current) return; // 늦게 온 옛 응답은 버린다
          loaded.current = true;
          setItems(r.items);
          setError('');
          setUnread(r.unread);
        })
        .catch((e) => {
          if (!alive.current || mine !== seq.current) return;
          // 목록이 이미 보이는 동안의 스스로 한 확인 실패는 조용히 — 아직 한 번도 못 받았으면 어느 요청이든 안내와 「다시 시도」를 보인다
          if (!loaded.current) setError(e instanceof ApiError || e instanceof Error ? e.message : '알림을 불러오지 못했어요');
        });
    },
    [setUnread],
  );

  // 화면을 열 때 한 번(사람 요청), 그다음은 30초 확인이 끝날 때마다(개수가 확인될 때) 목록도 새로 읽는다 —
  // 이 스스로 하는 목록 요청은 첫 불러오기가 실패했어도 모두 확인 요청이다(「다시 시도」만 사람 요청).
  useEffect(() => {
    load(started.current);
    started.current = true;
  }, [load, version]);

  const shown = (items ?? []).filter((a) => filter === '전체' || !a.read);
  const groups = [
    { name: '오늘', items: shown.filter((a) => isToday(a.createdAt)) },
    { name: '이전', items: shown.filter((a) => !isToday(a.createdAt)) },
  ].filter((g) => g.items.length > 0);
  const hasUnread = unread > 0;
  useScrollMemory(items !== null); // 글을 보고 뒤로 오면 보던 자리에서 이어진다 (#1243)

  const open = async (a: Alert) => {
    if (busy) return;
    if (!a.read) {
      setBusy(true);
      setItems((cur) => cur && cur.map((x) => (x.id === a.id ? { ...x, read: true } : x)));
      if (unread < 100) setUnread(unread - 1); // 100 은 「100 이상」이라 줄이지 않고 서버 개수를 다시 받는다
      try {
        await readAlert(a.id);
      } catch {
        // 못 읽음으로 바꿔도 글로는 간다 — 개수는 서버 값으로 다시 맞춰진다
      }
      seq.current++; // 읽음이 끝난 뒤에 번호를 올려, 그 사이 떠난 옛 목록이 읽음 표시를 되돌리지 못하게
      refresh();
      if (!alive.current) return;
      setBusy(false);
    }
    nav(`/posts/${a.postId}`, { state: { from: '/alerts' } }); // 글의 「목록」이 알림으로 돌아온다 (#1243)
  };

  const readAll = async () => {
    if (busy || !hasUnread) return;
    setBusy(true);
    setError('');
    try {
      await readAllAlerts();
      seq.current++; // POST 가 끝난 뒤에 번호를 올려, 그 사이 떠난 옛 목록을 버린다
      if (!alive.current) return;
      setItems((cur) => cur && cur.map((x) => ({ ...x, read: true })));
      setUnread(0);
      refresh();
    } catch (e) {
      if (alive.current) setError(e instanceof Error ? e.message : '읽음으로 바꾸지 못했어요');
    } finally {
      if (alive.current) setBusy(false);
    }
  };

  return (
    <div className="mx-auto flex max-w-[760px] flex-col gap-[18px]">
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="m-0 text-[28px] font-black tracking-tight">알림</h1>
        <span
          role="status"
          className={cn('rounded-xl px-3 py-[5px] text-sm font-extrabold', hasUnread ? 'bg-[#ffeef0] text-[#b4232f]' : 'bg-ink/[0.06] text-ink-sub')}
        >
          {hasUnread ? `안 읽음 ${countLabel(unread)}` : '모두 읽음'}
        </span>
        <Button variant="outline" className="ml-auto h-11 rounded-[14px] px-4 text-sm" onClick={readAll} disabled={!hasUnread || busy}>
          모두 읽음
        </Button>
      </div>

      <div role="group" aria-label="알림 거르기" className="inline-flex flex-wrap gap-0.5 self-start rounded-[14px] bg-ink/5 p-1">
        {FILTERS.map((f) => (
          <button
            key={f}
            type="button"
            aria-pressed={filter === f}
            onClick={() => setFilter(f)}
            className={cn(
              'h-11 rounded-[11px] border-0 px-4 text-sm',
              filter === f ? 'bg-white font-extrabold text-ink shadow-sm' : 'bg-transparent font-medium text-ink-sub',
            )}
          >
            {f}
          </button>
        ))}
      </div>

      {error && (
        <p role="alert" className="text-sm font-semibold text-danger">
          {error}
          {items === null && (
            <Button variant="ghost" size="sm" className="ml-2" onClick={() => load(false)}>
              다시 시도
            </Button>
          )}
        </p>
      )}

      {items === null && !error && <p className="py-10 text-center text-sm text-ink-mute">불러오는 중…</p>}

      {groups.map((g) => (
        <section key={g.name} aria-label={g.name} className="glass-card px-3.5 pb-2 pt-[18px]">
          <h2 className="mx-2.5 mb-1.5 text-sm font-extrabold text-ink-sub">{g.name}</h2>
          {g.items.map((a) => {
            const like = a.kind === 'LIKE' || a.kind === 'COMMENT_LIKE'; // 하트 뱃지
            const quoted = a.kind !== 'LIKE'; // 글 공감만 글 제목을 그대로, 나머지는 「댓글 내용」
            return (
              <button
                key={a.id}
                type="button"
                onClick={() => open(a)}
                className={cn(
                  'alert-row mb-1 box-border flex w-full items-center gap-3.5 rounded-2xl border-0 px-2.5 py-3.5 text-left',
                  a.read ? 'bg-transparent' : 'bg-accent/[0.08]',
                )}
              >
                <span className="relative inline-flex shrink-0">
                  <Avatar name={a.actor} photo={a.actorPhoto} className="size-[46px] text-[17px] font-extrabold" />
                  <span
                    aria-hidden="true"
                    className={cn(
                      'absolute -bottom-[5px] -right-[7px] box-border inline-flex size-[22px] items-center justify-center rounded-full border-2 border-white',
                      like ? 'bg-[#f04452]' : 'bg-[#3182f6]',
                    )}
                  >
                    <svg width="11" height="11" viewBox="0 0 24 24" fill="#ffffff">
                      <path d={like ? HEART : BUBBLE} />
                    </svg>
                  </span>
                </span>
                <span className="flex min-w-0 flex-1 flex-col gap-[3px]">
                  <span className="text-[15px] leading-normal">
                    <b>{a.actor}</b>
                    {WHAT[a.kind] ?? '님이 알림을 남겼어요'}
                  </span>
                  <span className="truncate text-sm text-ink-sub">{quoted ? `「${a.quote}」` : a.quote}</span>
                  <span className="text-[13px] text-[#5a6472]" title={formatDate(a.createdAt).full}>
                    {alertTime(a.createdAt)}
                  </span>
                </span>
                <span className={cn('shrink-0 text-xs font-extrabold', a.read ? 'text-[#5a6472]' : 'text-[#4338ca]')}>
                  {a.read ? '읽음' : '새 알림'}
                </span>
              </button>
            );
          })}
        </section>
      ))}

      {items !== null && shown.length === 0 && (
        <section className="glass-card flex flex-col items-center gap-3 px-6 py-[72px] text-center">
          <Bell size={56} strokeWidth={1.8} color="#a9b1bd" aria-hidden="true" />
          <b className="text-[19px]">다 읽었어요</b>
          <span className="text-[15px] text-ink-sub">내 글에 댓글이나 공감이 달리면 여기에 알려 드려요</span>
        </section>
      )}
    </div>
  );
}
