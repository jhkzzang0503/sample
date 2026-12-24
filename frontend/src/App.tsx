import { Route, Routes } from 'react-router-dom';
import { Layout } from '@/components/Layout';
import PostListPage from '@/pages/PostListPage';
import PostDetailPage from '@/pages/PostDetailPage';
import PostWritePage from '@/pages/PostWritePage';
import NotFoundPage from '@/pages/NotFoundPage';
import LoginPage from '@/pages/LoginPage';
import SignupPage from '@/pages/SignupPage';
import ProfilePage from '@/pages/ProfilePage';
import AdminPage from '@/pages/AdminPage';
import AlertsPage from '@/pages/AlertsPage';
import SearchPage from '@/pages/SearchPage';
import { RequireAuth } from '@/components/RequireAuth';

/** 화면마다 주소를 갖는다 — 목록 `/` · 글 `/posts/:id` · 쓰기 `/write` (#1070) · 고치기 `/posts/:id/edit` (#1115) · 내 정보 `/profile` (#1112) · 관리자 `/admin` (#1114) · 알림 `/alerts` (#1120) · 검색 `/search` (#1124) · 로그인 `/login` · 가입 `/signup` (#1071). 앞의 여덟은 로그인해야 열린다. */
export default function App() {
  return (
    <Routes>
      <Route path="login" element={<LoginPage />} />
      <Route path="signup" element={<SignupPage />} />
      <Route element={<RequireAuth />}>
        <Route element={<Layout />}>
          <Route index element={<PostListPage />} />
          <Route path="posts/:id" element={<PostDetailPage />} />
          <Route path="write" element={<PostWritePage />} />
          <Route path="posts/:id/edit" element={<PostWritePage />} />
          <Route path="profile" element={<ProfilePage />} />
          <Route path="alerts" element={<AlertsPage />} />
          <Route path="search" element={<SearchPage />} />
          <Route path="admin" element={<AdminPage />} />
          <Route path="*" element={<NotFoundPage />} />
        </Route>
      </Route>
    </Routes>
  );
}
