import type { Comment } from '@/api';

export type Sort = '인기' | '최신';

/** 줄 차례의 기억 (#1119) — 최상위 댓글의 차례와 베스트. 다시 정하는 때(처음 불러옴 · 정렬 단추 뒤 새 목록 · 최상위 댓글을 새로 씀)에만 만든다. */
export type Layout = { sort: Sort; tops: number[]; bestId: number | null };

/**
 * 차례를 새로 정한다 — 인기: 최상위 댓글을 공감 수 많은 순(같으면 먼저 쓴 것)으로, 최신: 늦게 쓴 것부터. 지운 줄(대댓글이 남은 것)은 공감이 없으므로 인기에서 뒤로 간다.
 * 베스트는 인기순일 때 지우지 않은 최상위 중 공감 1 이상의 가장 많은 한 건(같으면 먼저 쓴 것). 서버가 준 공감 수로만 정한다.
 */
export function makeLayout(list: Comment[], sort: Sort): Layout {
  const tops = list.filter((c) => c.parentId === null);
  const live = tops.filter((c) => !c.deleted).sort((a, b) => b.likeCount - a.likeCount || a.id - b.id);
  const best = live[0] && live[0].likeCount >= 1 ? live[0].id : null;
  const order = sort === '인기' ? [...live, ...tops.filter((c) => c.deleted).sort((a, b) => a.id - b.id)] : [...tops].sort((a, b) => b.id - a.id);
  return { sort, tops: order.map((c) => c.id), bestId: sort === '인기' ? best : null };
}

/**
 * 기억해 둔 차례대로 줄을 놓는다 — 새로 받은 목록에 없는 줄(지운 것)은 빠지고, 새 최상위 댓글(남이 쓴 것)은 맨 아래, 대댓글은 부모 아래에 오래된 순.
 * 베스트는 기억해 둔 것이 아직 지우지 않은 줄일 때만 남는다.
 */
export function placeRows(list: Comment[], layout: Layout): { rows: Comment[]; bestId: number | null } {
  const byId = new Map(list.map((c) => [c.id, c]));
  const known = new Set(layout.tops);
  const fresh = list
    .filter((c) => c.parentId === null && !known.has(c.id))
    .sort((a, b) => a.id - b.id)
    .map((c) => c.id);
  const rows: Comment[] = [];
  for (const id of [...layout.tops, ...fresh]) {
    const t = byId.get(id);
    if (!t) continue;
    rows.push(t);
    list
      .filter((r) => r.parentId === id)
      .sort((a, b) => a.id - b.id)
      .forEach((r) => rows.push(r));
  }
  const best = layout.bestId !== null && byId.get(layout.bestId) && !byId.get(layout.bestId)!.deleted ? layout.bestId : null;
  return { rows, bestId: layout.sort === '인기' ? best : null };
}
