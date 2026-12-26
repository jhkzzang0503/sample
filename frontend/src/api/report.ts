import { call } from './http';

/** 신고 (#1127) — 사유는 코드로 보내고 글자는 화면이 붙인다(시안의 넷). 자세한 내용은 선택이며 200자까지 — 서버도 다시 본다. */
export const REPORT_REASONS = [
  { code: 'AD', label: '광고 · 도배' },
  { code: 'ABUSE', label: '욕설 · 비방' },
  { code: 'PRIVACY', label: '개인정보' },
  { code: 'ETC', label: '기타' },
] as const;
export type ReportReason = (typeof REPORT_REASONS)[number]['code'];
export const REPORT_DETAIL_MAX = 200;
const reportBody = (reason: ReportReason, detail: string) => JSON.stringify({ reason, detail: detail.trim() || undefined });
/** 이미 신고했으면 409 (ApiError.status) */
export const reportPost = (id: number, reason: ReportReason, detail: string) =>
  call<{ reported: boolean }>(`/api/posts/${id}/report`, { method: 'POST', body: reportBody(reason, detail) });
export const reportComment = (id: number, reason: ReportReason, detail: string) =>
  call<{ reported: boolean }>(`/api/comments/${id}/report`, { method: 'POST', body: reportBody(reason, detail) });
