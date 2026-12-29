import { call } from './http';

/** 알림 한 건 (#1120). quote 는 인용할 글 — 댓글 · 답글이면 그 댓글, 공감이면 글 제목. 종류는 문자열이라 뒤 이슈가 더할 수 있다. */
export type Alert = {
  id: number;
  kind: 'COMMENT' | 'REPLY' | 'LIKE' | string;
  actor: string;
  actorPhoto?: string | null;
  postId: number;
  commentId: number | null;
  quote: string;
  createdAt: string;
  read: boolean;
};
/** 최근 알림(100건까지)과 안 읽은 개수 — 개수는 100 에서 멈춘다(화면은 99+). */
export type AlertList = { items: Alert[]; unread: number };
export const listAlerts = (background = false) => call<AlertList>('/api/alerts', undefined, background);
/** reports — 처리할 신고 수(100 에서 멈춤 · #1363). 관리자에게만 온다. */
export const alertCount = (background = false) => call<{ unread: number; reports?: number }>('/api/alerts/count', undefined, background);
export const readAlert = (id: number) => call<void>(`/api/alerts/${id}/read`, { method: 'POST' });
export const readAllAlerts = () => call<void>('/api/alerts/read-all', { method: 'POST' });
