import { call } from './http';
import type { ReactionKind } from './post';

// ---- 홈 (#1122) ----
/** 홈 글 카드 — 본문은 앞부분(preview)만 온다. myReaction 은 지금 회원이 고른 반응. */
export type HomeCard = {
  id: number;
  title: string;
  preview: string;
  boardId: number;
  boardName: string;
  author: string;
  authorPhoto: string | null;
  createdAt: string;
  viewCount: number;
  likeCount: number;
  commentCount: number;
  myReaction: ReactionKind | null;
};
/** 정렬 — 인기(최근 7일 공감 + 댓글 · 처음) · 최신 · 댓글 많은(최근 7일) */
export type HomeSort = 'popular' | 'latest' | 'comments';
export type Home = {
  boards: { id: number; name: string; count: number }[];
  notice: { id: number; title: string; author: string; createdAt: string } | null;
  /** 이번 주(월요일 0시부터) 내가 쓴 글 · 댓글, 그 글들이 받은 공감 */
  week: { posts: number; comments: number; likes: number };
  /** 오늘 올라온 글 · 댓글 */
  today: { posts: number; comments: number };
};
export const getHome = () => call<Home>('/api/home');
export const getHomePosts = (sort: HomeSort) => call<{ sort: HomeSort; posts: HomeCard[] }>(`/api/home/posts?sort=${sort}`);
