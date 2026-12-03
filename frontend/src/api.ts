export type Post = {
  id: number;
  title: string;
  content: string;
  author: string;
  createdAt: string;
};

export type NewPost = Pick<Post, 'title' | 'content' | 'author'>;

async function call<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(path, { headers: { 'Content-Type': 'application/json' }, ...init });
  if (!res.ok) {
    // 서버 안내 문구가 있으면 보여 준다 (#133 · 예: 「제목은 100자 이하로 입력하세요」)
    const body = await res.json().catch(() => null);
    throw new Error(body?.message ?? `요청 실패 (${res.status})`);
  }
  return res.status === 204 ? (undefined as T) : res.json();
}

export const listPosts = () => call<Post[]>('/api/posts');
export const createPost = (p: NewPost) => call<Post>('/api/posts', { method: 'POST', body: JSON.stringify(p) });
export const deletePost = (id: number) => call<void>(`/api/posts/${id}`, { method: 'DELETE' });
