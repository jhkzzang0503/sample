import { call } from './http';

/** 댓글 한 건 (#1117). 지운 댓글(deleted)은 내용 · 글쓴이가 비어 오고, 대댓글이 남아 있을 때만 온다. */
export type Comment = {
  id: number;
  parentId: number | null;
  author: string;
  postAuthor: boolean;
  mine: boolean;
  deleted: boolean;
  content: string;
  createdAt: string | null;
  /** 글쓴이의 프로필 사진 주소 (#1118) — 없으면 기본 아이콘 */
  authorPhoto?: string | null;
  /** 댓글 공감 (#1119) — 공감 수 · 내가 공감했는가 */
  likeCount: number;
  liked: boolean;
};
/** 댓글 공감 켜기 · 취소 응답 (#1119) — 글 공감(LikeState)과 따로 둔다 */
export type CommentLikeState = { liked: boolean; likeCount: number };
export const COMMENT_MAX = 300;
export const listComments = (postId: number) => call<Comment[]>(`/api/posts/${postId}/comments`);
export const createComment = (postId: number, content: string, parentId?: number) =>
  call<Comment>(`/api/posts/${postId}/comments`, { method: 'POST', body: JSON.stringify({ content, parentId }) });
export const likeComment = (id: number) => call<CommentLikeState>(`/api/comments/${id}/like`, { method: 'PUT' });
export const unlikeComment = (id: number) => call<CommentLikeState>(`/api/comments/${id}/like`, { method: 'DELETE' });
export const deleteComment = (id: number) => call<void>(`/api/comments/${id}`, { method: 'DELETE' });
