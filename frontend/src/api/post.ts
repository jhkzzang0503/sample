import { PAGE_SIZE, call } from './http';
import type { ImageRef } from './image';

export type Post = {
  id: number;
  title: string;
  content: string;
  author: string;
  createdAt: string;
  boardId: number;
  boardName: string;
  /** 조회 수 (#1115) */
  viewCount: number;
  /** 글 한 건을 받았을 때만 — 지금 회원이 쓴 글인가(수정 · 삭제 단추를 보일지 · 막는 것은 서버). 목록에는 없다. */
  mine?: boolean;
  /** 글 한 건을 받았을 때만 — 글쓴이가 쓴 글 수 */
  authorPostCount?: number;
  /** 글 한 건을 받았을 때만 — 붙은 사진 (#1118). 목록에는 장수(imageCount)만 온다. */
  images?: ImageRef[];
  /** 목록에서만 — 붙은 사진 수 (#1118) */
  imageCount?: number;
  /** 글쓴이의 프로필 사진 주소 (#1118) — 없으면 기본 아이콘 */
  authorPhoto?: string | null;
  /** 질문 게시판의 「해결」 표시 (#1117) */
  solved: boolean;
  /** 지우지 않은 댓글 수(대댓글 포함) · 답변 수(글쓴이가 아닌 사람의 최상위 댓글) (#1117) */
  commentCount: number;
  answerCount: number;
  /** 공감(LIKE) 수 (#1116) — 목록 · 한 건 모두. 도움돼요 · 재밌어요는 세지 않는다 */
  likeCount: number;
  /** 글 한 건을 받았을 때만 — 도움돼요 · 재밌어요 수와 지금 회원이 고른 반응 (#1121) */
  helpfulCount?: number;
  funnyCount?: number;
  myReaction?: ReactionKind | null;
  /** 글 한 건을 받았을 때만 — 글쓴이가 받은 공감(LIKE) 수 */
  authorLikeCount?: number;
  /** 글 한 건을 받았을 때만 — 지금 회원이 저장한 글인가 (#1126) */
  saved?: boolean;
};

/** 글 반응 세 가지 (#1121) — 공감 · 도움돼요 · 재밌어요 */
export type ReactionKind = 'LIKE' | 'HELPFUL' | 'FUNNY';

/** 반응 고르기 · 취소 응답 (#1116 · #1121) — 내 반응(없으면 null)과 종류별 개수 */
export type ReactionState = { myReaction: ReactionKind | null; likeCount: number; helpfulCount: number; funnyCount: number };

/** 게시판 (#1113). writable — 지금 회원이 글을 쓸 수 있는지(막는 것은 서버). 숨긴 게시판은 오지 않는다. */
export type Board = { id: number; name: string; writable: boolean; adminOnly: boolean; intro: string };

/** 글 목록 한 페이지 (#134). page 는 0부터. */
export type PostPage = {
  content: Post[];
  totalElements: number;
  totalPages: number;
  page: number;
  size: number;
};

/** 글쓰기 요청 — 작성자는 서버가 로그인한 회원의 닉네임으로 채운다 (#1071). */
export type NewPost = Pick<Post, 'title' | 'content' | 'boardId'> & {
  /** 붙일 사진 번호(순서 그대로 · 최대 3장). 고치기에서 안 보내면 사진은 그대로 (#1118). */
  imageIds?: number[];
};

export const listBoards = () => call<Board[]>('/api/boards');
/** status — 질문 게시판에서만: waiting(해결 안 된 글 전부) · solved (#1117) */
export type QuestionStatus = 'waiting' | 'solved';
export const listPosts = (page = 0, size = PAGE_SIZE, board?: number, status?: QuestionStatus) =>
  call<PostPage>(`/api/posts?page=${page}&size=${size}${board === undefined ? '' : `&board=${board}`}${status ? `&status=${status}` : ''}`);
/** 글 검색 (#1124) — field: all · title · content · author. board 가 없으면 전체 게시판. signal 로 이어진 요청을 취소한다. */
export const searchPosts = (a: { q: string; field: string; board?: number; page: number }, signal?: AbortSignal) =>
  call<PostPage>(
    `/api/posts/search?q=${encodeURIComponent(a.q)}&field=${a.field}&page=${a.page}&size=${PAGE_SIZE}${a.board === undefined ? '' : `&board=${a.board}`}`,
    { signal },
  );
/** count=false 면 조회 수를 더하지 않는다 — 글 고치기 화면이 글을 불러올 때 (#1115). */
export const getPost = (id: number, count = true) => call<Post>(`/api/posts/${id}${count ? '' : '?count=false'}`);
export const createPost = (p: NewPost) => call<Post>('/api/posts', { method: 'POST', body: JSON.stringify(p) });
export const updatePost = (id: number, p: NewPost) => call<Post>(`/api/posts/${id}`, { method: 'PUT', body: JSON.stringify(p) });
export const reactPost = (id: number, kind: ReactionKind) =>
  call<ReactionState>(`/api/posts/${id}/reaction`, { method: 'PUT', body: JSON.stringify({ kind }) });
export const unreactPost = (id: number) => call<ReactionState>(`/api/posts/${id}/reaction`, { method: 'DELETE' });
/** 글 저장 · 저장 취소 (#1126) — 같은 글을 또 보내도 결과가 같다 */
export const savePost = (id: number) => call<{ saved: boolean }>(`/api/posts/${id}/save`, { method: 'PUT' });
export const unsavePost = (id: number) => call<{ saved: boolean }>(`/api/posts/${id}/save`, { method: 'DELETE' });
export const deletePost = (id: number) => call<void>(`/api/posts/${id}`, { method: 'DELETE' });
/** 해결 표시 · 풀기 (#1117) — 글쓴이만 */
export const setSolved = (id: number, solved: boolean) =>
  call<Post>(`/api/posts/${id}/solved`, { method: 'PUT', body: JSON.stringify({ solved }) });
/** 질문 게시판 위 안내 띠의 숫자 (#1117) — firstAnswerMinutes 는 답 달린 글이 없으면 null */
export type AnswerStats = { total: number; solved: number; solvedPercent: number; firstAnswerMinutes: number | null };
export const answerStats = (board: number) => call<AnswerStats>(`/api/posts/answer-stats?board=${board}`);
