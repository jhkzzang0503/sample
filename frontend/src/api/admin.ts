import { PAGE_SIZE, call } from './http';

/** 관리자 게시판 관리 (#1114) — 숨긴 게시판도 오고, postCount 는 숨긴 것도 센다. */
export type AdminBoard = { id: number; name: string; postCount: number; hidden: boolean; adminOnly: boolean };
export const adminBoards = () => call<AdminBoard[]>('/api/admin/boards');
export const addAdminBoard = (name: string) =>
  call<AdminBoard>('/api/admin/boards', { method: 'POST', body: JSON.stringify({ name }) });
/** 숨김 여부를 정해서 보낸다(켜고 끄기가 아님) — 빠르게 두 번 눌러도 같은 결과. */
export const setBoardHidden = (id: number, hidden: boolean) =>
  call<AdminBoard>(`/api/admin/boards/${id}/hidden`, { method: 'PUT', body: JSON.stringify({ hidden }) });

/** 관리자 신고 처리 (#1128) — 처리 상태는 정해서 보낸다(WAIT 기다림 · HIDE 숨김 · PASS 문제없음). 신고자는 오지 않는다. */
export type ReportStatus = 'WAIT' | 'HIDE' | 'PASS';
export type AdminReport = {
  id: number;
  kind: 'POST' | 'COMMENT';
  /** 글은 제목, 댓글은 내용 앞부분 — 신고할 때의 사본 */
  title: string;
  content: string;
  /** 댓글이면 그 댓글이 달린 글의 제목 */
  context: string | null;
  author: string;
  reason: string;
  detail: string | null;
  createdAt: string;
  status: ReportStatus;
  /** 글(댓글)이 아직 있는가 — 쓴 사람이 지웠으면 false (신고와 사본은 남는다) */
  available: boolean;
  /** 지금 볼 수 있는 글로 가는 번호 — 숨긴 · 지워진 것은 null */
  postId: number | null;
};
/** 관리자 목록 한 쪽 — 글 목록과 같은 모양(page 는 0부터). */
export type AdminPage<T> = { content: T[]; totalElements: number; totalPages: number; page: number; size: number };
/** open — 처리를 기다리는 신고 전체 수(쪽과 상관없이). 기다리는 것이 먼저(오래된 것부터), 처리한 것은 최신순으로 뒤에 온다. */
export type AdminReportPage = AdminPage<AdminReport> & { open: number };
export const adminReports = (page = 0) => call<AdminReportPage>(`/api/admin/reports?page=${page}&size=${PAGE_SIZE}`);
export const setReportStatus = (id: number, status: ReportStatus) =>
  call<{ done: boolean }>(`/api/admin/reports/${id}/status`, { method: 'PUT', body: JSON.stringify({ status }) });

export type AdminMember = { id: number; nickname: string; reportCount: number; suspended: boolean; admin: boolean; me: boolean };
/** q — 닉네임에 들어 있는 글자(비우면 전체). 신고를 많이 받은 순. */
export const adminMembers = (page = 0, q = '') =>
  call<AdminPage<AdminMember>>(`/api/admin/members?page=${page}&size=${PAGE_SIZE}&q=${encodeURIComponent(q)}`);
export const setMemberSuspended = (id: number, suspended: boolean) =>
  call<{ done: boolean }>(`/api/admin/members/${id}/suspended`, { method: 'PUT', body: JSON.stringify({ suspended }) });

export type AdminLogItem = { id: number; at: string; by: string; what: string; before: string | null; after: string | null };
export const adminLog = (page = 0) => call<AdminPage<AdminLogItem>>(`/api/admin/log?page=${page}&size=${PAGE_SIZE}`);
