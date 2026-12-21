import { FormEvent, useEffect, useState } from 'react';
import { createPost, deletePost, listPosts, Post } from './api';
import { formatDate } from './formatDate';

/** 페이지 버튼 번호 (0부터). 처음 · 끝 · 현재 ±2 만 보이고 사이는 '…' (#134). */
function pageItems(current: number, total: number): (number | '…')[] {
  const items: (number | '…')[] = [];
  for (let i = 0; i < total; i++) {
    if (i === 0 || i === total - 1 || Math.abs(i - current) <= 2) items.push(i);
    else if (items[items.length - 1] !== '…') items.push('…');
  }
  return items;
}

// 제목은 100자까지 (#133). 서버와 같게 코드포인트로 센다 — 한글 · 이모지도 한 글자.
const TITLE_MAX = 100;
// 내용 4000자 · 작성자 20자 (#940). 내용은 서버 DB 칸이 UTF-16 단위라 그 길이로도 잘라 준다.
const CONTENT_MAX = 4000;
const AUTHOR_MAX = 20;
const countChars = (s: string) => Array.from(s).length;
const cutChars = (s: string, max: number) => Array.from(s).slice(0, max).join('');
const cutContent = (s: string) => {
  const t = cutChars(s, CONTENT_MAX);
  if (t.length <= CONTENT_MAX) return t;
  let out = '';
  for (const ch of Array.from(t)) {
    if (out.length + ch.length > CONTENT_MAX) break;
    out += ch;
  }
  return out;
};
// 내용 칸에서 센 글자 수 — 남은 글자는 코드포인트 · UTF-16 중 더 적게 남은 쪽
const contentLeft = (s: string) => Math.min(CONTENT_MAX - countChars(s), CONTENT_MAX - s.length);

export default function App() {
  const [posts, setPosts] = useState<Post[]>([]);
  const [page, setPage] = useState(0);
  const [totalPages, setTotalPages] = useState(0);
  const [totalElements, setTotalElements] = useState(0);
  const [loaded, setLoaded] = useState(false);
  const [open, setOpen] = useState<number | null>(null);
  const [error, setError] = useState('');
  const [form, setForm] = useState({ title: '', content: '', author: '' });

  // 마지막 페이지를 넘으면(글을 지워 페이지가 줄었을 때) 마지막 페이지로 돌아간다
  const load = (p: number = page): Promise<void> =>
    listPosts(p)
      .then((r): Promise<void> | void => {
        if (r.content.length === 0 && r.totalPages > 0 && p >= r.totalPages) return load(r.totalPages - 1);
        setPosts(r.content);
        setPage(r.page);
        setTotalPages(r.totalPages);
        setTotalElements(r.totalElements);
        setLoaded(true);
      })
      .catch((e) => setError(e.message));
  useEffect(() => { load(0); }, []);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setError('');
    try {
      await createPost(form);
      setForm({ title: '', content: '', author: form.author });
      load(0); // 새 글은 첫 페이지 맨 위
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
        <div className="field">
          <textarea placeholder="내용" rows={3} value={form.content} onChange={(e) => setForm({ ...form, content: cutContent(e.target.value) })} />
          <span className="counter">{contentLeft(form.content)}자 남음</span>
        </div>
        <div className="row">
          <div className="field">
            <input placeholder="작성자" value={form.author} onChange={(e) => setForm({ ...form, author: cutChars(e.target.value, AUTHOR_MAX) })} />
            <span className="counter">{AUTHOR_MAX - countChars(form.author)}자 남음</span>
          </div>
          <button type="submit">글쓰기</button>
        </div>
        {error && <p className="error">{error}</p>}
      </form>

      {loaded && <p className="count">전체 {totalElements}건</p>}

      {loaded && posts.length === 0 && <p className="empty">아직 글이 없습니다</p>}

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

      {totalPages > 0 && (
        <nav className="pager">
          <button className="page" disabled={page === 0} onClick={() => load(page - 1)}>이전</button>
          {pageItems(page, totalPages).map((it, i) =>
            it === '…' ? (
              <span key={`gap${i}`} className="gap">…</span>
            ) : (
              <button key={it} className={it === page ? 'page current' : 'page'} onClick={() => load(it)}>{it + 1}</button>
            ),
          )}
          <button className="page" disabled={page >= totalPages - 1} onClick={() => load(page + 1)}>다음</button>
        </nav>
      )}
    </main>
  );
}
