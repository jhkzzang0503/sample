import { useCallback, useEffect } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Link, useLocation, useSearchParams } from 'react-router-dom';
import { listMyComments, listMyLikes, listMyPosts, listMySaves } from '@/api';
import { formatAgo, formatDate, formatLong } from '@/formatDate';
import { boardTone } from '@/lib/board';
import { useAuth } from '@/lib/auth';
import { parseCount } from '@/lib/author';
import { clip, pageItems } from '@/lib/text';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';

/** 내 활동의 네 목록 — 쓴 글 · 댓글 · 공감한 글 (#1125) · 저장한 글 (#1126). */
const TABS = [
  { key: 'posts', label: '쓴 글', empty: '아직 쓴 글이 없어요' },
  { key: 'comments', label: '댓글', empty: '아직 쓴 댓글이 없어요' },
  { key: 'likes', label: '공감한 글', empty: '아직 공감한 글이 없어요' },
  { key: 'saves', label: '저장한 글', empty: '아직 저장한 글이 없어요' },
] as const;
type Tab = (typeof TABS)[number]['key'];

/** 한 줄 — 이름표 · 제목 · 부제. 누르면 그 글로 간다. */
type Row = { key: string; postId: number; board: string; title: string; sub: string };
type Data = { tab: Tab; page: number; rows: Row[]; totalPages: number };

// 쪽 번호가 너무 크면 서버 · 계산이 못 다루니 여기서 자른다 — 넘으면 첫 쪽으로 본다.
const PAGE_CAP = 1_000_000;
// 시안의 카드 — 프로필 카드와 같은 반투명 흰 바탕 · 흐림 · 24px. 안쪽 여백은 시안대로(휴대폰 20/18 · 넓으면 24/28).
const CARD = '!rounded-3xl border-edge/95 bg-surface/80 px-[18px] py-5 backdrop-blur-[18px] backdrop-saturate-[1.4] xs:px-7 xs:py-6';
// 쪽 단추 — 시안: 44px 칸 · 모서리 12
const pg = 'inline-flex h-11 min-w-11 items-center justify-center rounded-xl px-2 text-sm';

/** 시안의 시각 — 방금 · n분 전 · n시간 전 · 어제 · 12월 18일 (올해가 아니면 연도도). */
function when(iso: string): string {
  const ago = formatAgo(iso);
  if (ago === '방금' || ago.endsWith('전')) return ago;
  if (formatDate(iso).short.startsWith('어제')) return '어제';
  return formatLong(iso).replace(/ \d{1,2}:\d{2}$/, '');
}

/** 저장한 글의 시각 — 시안: 「12월 17일에 저장」. 방금 · n분 전 · 어제는 조사 없이 「3시간 전 저장」. */
function savedWhen(iso: string): string {
  const w = when(iso);
  return /^(방금|어제)$|전$/.test(w) ? `${w} 저장` : `${w}에 저장`;
}

/** 한 탭 · 한 쪽을 받아 화면의 줄 모양으로 바꾼다. */
async function load(tab: Tab, page: number): Promise<Data> {
  if (tab === 'comments') {
    const r = await listMyComments(page);
    const rows = r.content.map((c) => ({ key: `c${c.id}`, postId: c.postId, board: c.boardName, title: c.postTitle, sub: `「${clip(c.content, 60)}」 · ${when(c.createdAt)}` }));
    return { tab, page, rows, totalPages: r.totalPages };
  }
  if (tab === 'saves') {
    const r = await listMySaves(page);
    const rows = r.content.map((s) => ({ key: `s${s.postId}`, postId: s.postId, board: s.boardName, title: s.title, sub: `${s.author} · ${savedWhen(s.savedAt)}` }));
    return { tab, page, rows, totalPages: r.totalPages };
  }
  const r = await (tab === 'posts' ? listMyPosts : listMyLikes)(page);
  const rows = r.content.map((p) => ({
    key: `p${p.id}`,
    postId: p.id,
    board: p.boardName,
    title: p.title,
    sub: tab === 'posts' ? `${when(p.createdAt)} · 공감 ${p.likeCount} · 댓글 ${p.commentCount}` : `${p.author} · ${when(p.createdAt)}`,
  }));
  return { tab, page, rows, totalPages: r.totalPages };
}

/**
 * 내 활동 — 확정 시안의 「내 정보의 내 활동」 (#1125). 쓴 글 · 댓글 · 공감한 글을 쪽으로 넘겨 본다.
 * 탭 · 쪽은 주소(`/profile?tab=comments&page=2` · 쪽은 1부터 · 첫 탭 · 첫 쪽은 생략)에 둬서, 글을 보고 뒤로 오면 보던 곳으로 돌아온다.
 * 같은 화면(내 정보)의 주소만 바뀌므로 고치던 닉네임 · 소개 · 사진은 그대로 남는다. 잘못된 값은 첫 탭 · 첫 쪽으로 본다.
 */
export function MyActivity() {
  const [params, setParams] = useSearchParams();
  const location = useLocation();
  // 글을 열면 「목록」 단추 · 글을 지운 뒤 이동이 이 주소(탭 · 쪽)로 돌아오게 넘긴다 — 게시판 목록과 같은 방식
  const from = location.pathname + location.search;
  // 닉네임을 바꿔 저장하면 목록을 다시 받는다 — 「공감한 글」 부제의 작성자 · 내 글의 이름이 새 닉네임으로 보이게(탭 · 쪽 · 화면 자리는 그대로)
  const member = useAuth().member;
  const loginId = member?.loginId;
  const nickname = member?.nickname;
  const tab = TABS.find((t) => t.key === params.get('tab'))?.key ?? 'posts';
  const page = Math.max(0, (parseCount(params.get('page'), PAGE_CAP) ?? 1) - 1);

  const go = useCallback(
    (nextTab: Tab, p: number, replace = false) => {
      const q = new URLSearchParams(params);
      if (nextTab === 'posts') q.delete('tab');
      else q.set('tab', nextTab);
      if (p > 0) q.set('page', String(p + 1));
      else q.delete('page');
      setParams(q, { replace });
    },
    [params, setParams],
  );

  // 불러오기 (#1250) — 회원 · 닉네임 · 탭 · 쪽이 key 다. key 가 바뀌면 늦게 온 옛 응답은 옛 key 에 들어가 이 목록을 덮지 못한다.
  const query = useQuery({
    queryKey: ['my-activity', loginId, nickname, tab, page],
    queryFn: () => load(tab, page),
    // 같은 회원 · 같은 탭에서 쪽만 넘길 때만 앞 쪽을 둔다(빈 화면이 번쩍이지 않게) — 다른 탭 · 다른 회원의 줄은 두지 않는다
    placeholderData: (prev, prevQuery) => (prev && prev.tab === tab && prev.rows.length > 0 && prevQuery?.queryKey[1] === loginId ? prev : undefined),
  });
  // 「다시 시도」로 다시 받는 동안은 안내를 내린다. 받아 둔 목록이 있는데 뒤에서 다시 받다 실패하면 목록은 둔 채 안내만 더한다
  const error = query.isError && !query.isFetching ? (query.error instanceof Error ? query.error.message : '내 활동을 불러오지 못했어요') : '';
  // 마지막 쪽을 넘으면(지우거나 취소해 쪽이 줄었을 때 · 주소를 손으로 고쳤을 때) 마지막 쪽으로 돌아간다
  // 받아 둔 빈 쪽은 믿지 않는다 — 그 사이 줄이 늘었을 수 있으니, 다시 받기가 끝난 뒤에만 넘었다고 본다(그동안은 「불러오는 중」)
  const beyond = query.data !== undefined && !query.isPlaceholderData && query.data.rows.length === 0 && page > 0;
  const past = beyond && !query.isFetching;
  const lastPage = Math.max(0, (query.data?.totalPages ?? 1) - 1);
  useEffect(() => {
    if (past) go(tab, lastPage, true);
  }, [past, go, tab, lastPage]);

  const shown = query.data !== undefined && !beyond ? query.data : null;
  const loading = shown !== null && shown.page !== page;
  const empty = TABS.find((t) => t.key === tab)?.empty;

  return (
    <Card className={cn(CARD, 'flex flex-col gap-3.5')} aria-labelledby="my-activity-title">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 id="my-activity-title" className="m-0 text-xl font-black">
          내 활동
        </h2>
        <div role="group" aria-label="내 활동 종류" className="inline-flex flex-wrap gap-0.5 rounded-[14px] bg-ink/5 p-1 max-xs:w-full max-xs:flex-nowrap">
          {TABS.map((t) => (
            <button
              key={t.key}
              type="button"
              aria-pressed={t.key === tab}
              onClick={() => t.key !== tab && go(t.key, 0)}
              className={cn(
                'h-11 rounded-[11px] px-4 text-sm max-xs:flex-1 max-xs:whitespace-nowrap max-xs:px-1',
                t.key === tab ? 'bg-raised font-extrabold text-ink shadow-[0_2px_8px_rgba(0,0,0,.08)]' : 'font-medium text-ink-sub',
              )}
            >
              {t.label}
            </button>
          ))}
        </div>
      </div>

      <div aria-busy={shown === null && !error ? true : undefined}>
        {error && (
          <div role="alert" className="flex flex-col items-center gap-3 py-8 text-center">
            <span className="text-sm font-semibold text-danger">{error}</span>
            <Button type="button" variant="outline" className="h-11 rounded-[14px] px-4 text-sm" onClick={() => void query.refetch()}>
              다시 시도
            </Button>
          </div>
        )}
        {!error && shown === null && (
          <p role="status" className="py-8 text-center text-sm text-ink-mute">
            불러오는 중이에요
          </p>
        )}
        {shown && shown.rows.length === 0 && <p className="py-8 text-center text-sm text-ink-mute">{empty}</p>}
        {shown && shown.rows.length > 0 && (
          <ul className={cn('transition-opacity', loading && 'opacity-50')}>
            {shown.rows.map((r) => (
              <li key={r.key}>
                <Link
                  to={`/posts/${r.postId}`}
                  state={{ from }}
                  className="flex flex-col gap-1.5 rounded-[10px] border-b border-ink/[0.07] px-2.5 py-4 transition-[background] duration-150 hover:bg-[rgba(91,91,247,.06)] motion-reduce:transition-none"
                >
                  <span className="flex min-w-0 items-center gap-2">
                    <span className="flex-none rounded-lg px-2 py-[3px] text-xs font-extrabold" style={boardTone(r.board)}>
                      {r.board}
                    </span>
                    <b className="min-w-0 truncate text-base">{r.title}</b>
                  </span>
                  <span className="text-sm text-ink-sub [overflow-wrap:anywhere]">{r.sub}</span>
                </Link>
              </li>
            ))}
          </ul>
        )}
      </div>

      {shown && shown.totalPages > 1 && (
        <nav aria-label="페이지" className="flex flex-wrap justify-center gap-1.5 pt-1.5">
          {pageItems(page, shown.totalPages).map((it, i) =>
            it === '…' ? (
              <span key={`gap${i}`} className="inline-flex h-11 items-center px-1 text-ink-mute">
                …
              </span>
            ) : (
              <button
                key={it}
                type="button"
                className={cn(pg, it === page ? 'pointer-events-none bg-ink font-extrabold text-on-ink' : 'bg-surface/70')}
                aria-current={it === page ? 'page' : undefined}
                onClick={() => go(tab, it)}
              >
                {it + 1}
              </button>
            ),
          )}
        </nav>
      )}
    </Card>
  );
}
