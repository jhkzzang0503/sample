import { Route, Routes } from 'react-router-dom';
import { Layout } from '@/components/Layout';
import PostListPage from '@/pages/PostListPage';
import PostDetailPage from '@/pages/PostDetailPage';
import PostWritePage from '@/pages/PostWritePage';
import NotFoundPage from '@/pages/NotFoundPage';

/** 화면마다 주소를 갖는다 — 목록 `/` · 글 `/posts/:id` · 쓰기 `/write` (#1070). */
export default function App() {
  return (
    <Routes>
      <Route element={<Layout />}>
        <Route index element={<PostListPage />} />
        <Route path="posts/:id" element={<PostDetailPage />} />
        <Route path="write" element={<PostWritePage />} />
        <Route path="*" element={<NotFoundPage />} />
      </Route>
    </Routes>
  );
}
