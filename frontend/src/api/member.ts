import { PAGE_SIZE, call } from './http';
import type { PostPage } from './post';

/** 로그인한 회원 (#1071). admin — 관리자 화면 · 메뉴를 보일지(읽기용 · 막는 것은 서버 · #1114). */
export type Member = { loginId: string; nickname: string; bio: string; admin?: boolean; /** 프로필 사진 주소 (#1118) — 없으면 기본 아이콘 */ photo?: string };

/** 내 활동의 댓글 한 건 (#1125) — 내가 쓴 댓글과 그 글의 제목 · 게시판 */
export type MyComment = { id: number; postId: number; postTitle: string; boardName: string; content: string; createdAt: string };
/** 내 활동 목록 한 쪽 (#1125) — 글은 PostPage 와 같은 모양. page 는 0부터. */
export type MyActivityPage<T> = { content: T[]; totalElements: number; totalPages: number; page: number; size: number };
/** 내 활동 세 목록 (#1125) — 쓴 글 · 댓글 · 반응(공감 · 도움돼요 · 재밌어요)한 글. 모두 본인 것만. */
export const listMyPosts = (page = 0, size = PAGE_SIZE) => call<PostPage>(`/api/me/posts?page=${page}&size=${size}`);
export const listMyComments = (page = 0, size = PAGE_SIZE) => call<MyActivityPage<MyComment>>(`/api/me/comments?page=${page}&size=${size}`);
/** 내 활동의 저장한 글 한 건 (#1126) — 글의 게시판 · 제목 · 작성자와 저장한 시각 */
export type MySave = { postId: number; boardName: string; title: string; author: string; savedAt: string };
export const listMySaves = (page = 0, size = PAGE_SIZE) => call<MyActivityPage<MySave>>(`/api/me/saves?page=${page}&size=${size}`);
export const listMyLikes = (page = 0, size = PAGE_SIZE) => call<PostPage>(`/api/me/likes?page=${page}&size=${size}`);

export type SignupForm = { loginId: string; nickname: string; password: string };
export const signup = (f: SignupForm) => call<Member>('/api/auth/signup', { method: 'POST', body: JSON.stringify(f) });
export const login = (loginId: string, password: string) =>
  call<Member>('/api/auth/login', { method: 'POST', body: JSON.stringify({ loginId, password }) });
export const logout = () => call<void>('/api/auth/logout', { method: 'POST' });
export const me = () => call<Member>('/api/auth/me');

/** 내 정보 고치기 (#1112) — 고칠 대상은 로그인한 본인이라 아이디 · 번호는 보내지 않는다. */
export type ProfileForm = {
  nickname: string;
  bio: string;
  /** 먼저 올려 둔 프로필 사진으로 바꾼다 (#1118) */
  photoId?: number;
  /** 기본 아이콘으로 되돌린다 (#1118) */
  removePhoto?: boolean;
};
export const updateProfile = (f: ProfileForm) => call<Member>('/api/auth/me', { method: 'PUT', body: JSON.stringify(f) });
