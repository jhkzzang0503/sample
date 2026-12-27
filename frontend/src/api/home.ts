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
/** latestId — 이 목록을 읽기 바로 전의 가장 큰 글 번호. 새 글 확인의 기준 (#1123). */
export const getHomePosts = (sort: HomeSort) => call<{ sort: HomeSort; posts: HomeCard[]; latestId: number }>(`/api/home/posts?sort=${sort}`);
/** 새 글 확인 (#1123) — 화면이 스스로 보내는 요청(background): 로그인 만료를 늘리지 않고 401 에 화면을 옮기지 않는다. */
export const getNewPosts = (after: number) => call<{ posts: { id: number; author: string }[] }>(`/api/home/new?after=${after}`, undefined, true);
/** 알림을 눌렀을 때 그 새 글들의 카드 — 사람이 한 요청. */
export const getNewHomeCards = (after: number) => call<{ posts: HomeCard[] }>(`/api/home/posts?after=${after}`);
