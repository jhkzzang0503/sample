export type Post = {
  id: number;
  title: string;
  content: string;
  author: string;
  createdAt: string;
};

/** 글 목록 한 페이지 (#134). page 는 0부터. */
export type PostPage = {
  content: Post[];
  totalElements: number;
  totalPages: number;
  page: number;
  size: number;
};

export const PAGE_SIZE = 10;

export type NewPost = Pick<Post, 'title' | 'content' | 'author'>;

const OFFLINE = '서버에 연결할 수 없습니다';

/** 서버가 오류로 답한 경우 — 화면이 404(없는 글)와 그 밖을 나눠 보여 준다 (#1070). */
export class ApiError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}

async function call<T>(path: string, init?: RequestInit): Promise<T> {
  // 응답을 못 받으면 브라우저 원문 오류 대신 안내한다 (#554)
  const res = await fetch(path, { headers: { 'Content-Type': 'application/json' }, ...init }).catch(() => {
    throw new Error(OFFLINE);
  });
  if (!res.ok) {
    // 서버 안내 문구가 있으면 보여 준다 (#133 · 예: 「제목은 100자 이하로 입력하세요」)
    const body = await res.json().catch(() => null);
    // JSON 이 아닌 5xx 는 서버 앞단(프록시 등)이 서버에 못 닿은 응답으로 본다 (#554)
    if (res.status >= 500 && body === null) throw new Error(OFFLINE);
    throw new ApiError(body?.message ?? `요청 실패 (${res.status})`, res.status);
  }
  return res.status === 204 ? (undefined as T) : res.json();
}

export const listPosts = (page = 0, size = PAGE_SIZE) => call<PostPage>(`/api/posts?page=${page}&size=${size}`);
export const getPost = (id: number) => call<Post>(`/api/posts/${id}`);
export const createPost = (p: NewPost) => call<Post>('/api/posts', { method: 'POST', body: JSON.stringify(p) });
export const deletePost = (id: number) => call<void>(`/api/posts/${id}`, { method: 'DELETE' });
