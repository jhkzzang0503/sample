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

async function call<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(path, { headers: { 'Content-Type': 'application/json' }, ...init });
  if (!res.ok) throw new Error(`요청 실패 (${res.status})`);
  return res.status === 204 ? (undefined as T) : res.json();
}

export const listPosts = (page = 0, size = PAGE_SIZE) => call<PostPage>(`/api/posts?page=${page}&size=${size}`);
export const createPost = (p: NewPost) => call<Post>('/api/posts', { method: 'POST', body: JSON.stringify(p) });
export const deletePost = (id: number) => call<void>(`/api/posts/${id}`, { method: 'DELETE' });
