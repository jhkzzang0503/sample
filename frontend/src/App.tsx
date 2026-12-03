import { FormEvent, useEffect, useState } from 'react';
import { createPost, deletePost, listPosts, Post } from './api';
import { formatDate } from './formatDate';

// 제목은 100자까지 (#133). 서버와 같게 코드포인트로 센다 — 한글 · 이모지도 한 글자.
const TITLE_MAX = 100;
const countChars = (s: string) => Array.from(s).length;
const cutChars = (s: string, max: number) => Array.from(s).slice(0, max).join('');

export default function App() {
  const [posts, setPosts] = useState<Post[]>([]);
  const [open, setOpen] = useState<number | null>(null);
  const [error, setError] = useState('');
  const [form, setForm] = useState({ title: '', content: '', author: '' });

  const load = () => listPosts().then(setPosts).catch((e) => setError(e.message));
  useEffect(() => { load(); }, []);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setError('');
    try {
      await createPost(form);
      setForm({ title: '', content: '', author: form.author });
      load();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const remove = async (id: number) => {
    await deletePost(id).catch((e) => setError(e.message));
    load();
  };

  return (
    <main>
      <h1>게시판</h1>

      <form onSubmit={submit} className="card">
        <div className="field">
          <input placeholder="제목" value={form.title} onChange={(e) => setForm({ ...form, title: cutChars(e.target.value, TITLE_MAX) })} />
          <span className="counter">{TITLE_MAX - countChars(form.title)}자 남음</span>
        </div>
        <textarea placeholder="내용" rows={3} value={form.content} onChange={(e) => setForm({ ...form, content: e.target.value })} />
        <div className="row">
          <input placeholder="작성자" value={form.author} onChange={(e) => setForm({ ...form, author: e.target.value })} />
          <button type="submit">글쓰기</button>
        </div>
        {error && <p className="error">{error}</p>}
      </form>

      <ul className="list">
        {posts.map((p) => (
          <li key={p.id} className="card">
            <button className="title" onClick={() => setOpen(open === p.id ? null : p.id)}>{p.title}</button>
            <span className="meta" title={formatDate(p.createdAt).full}>{p.author} · {formatDate(p.createdAt).short}</span>
            {open === p.id && (
              <div className="body">
                <p>{p.content}</p>
                <button className="ghost" onClick={() => remove(p.id)}>삭제</button>
              </div>
            )}
          </li>
        ))}
      </ul>
    </main>
  );
}
