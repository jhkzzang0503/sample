import { Navigate, Route, Routes, useSearchParams } from 'react-router-dom';
import { Layout } from '@/components/Layout';
import HomePage from '@/pages/HomePage';
import PostListPage from '@/pages/PostListPage';
import PostDetailPage from '@/pages/PostDetailPage';
import PostWritePage from '@/pages/PostWritePage';
import NotFoundPage from '@/pages/NotFoundPage';
import LoginPage from '@/pages/LoginPage';
import SignupPage from '@/pages/SignupPage';
import ProfilePage from '@/pages/ProfilePage';
import AlertsPage from '@/pages/AlertsPage';
import AdminPage from '@/pages/AdminPage';
import SearchPage from '@/pages/SearchPage';
import { RequireAuth } from '@/components/RequireAuth';

/** 옛 목록 주소(`/?board=2` · `/?page=3` · `/?board=2&status=waiting`)는 게시판 목록으로 옮긴다 — 뒤로 가기에 옛 주소가 남지 않게 replace. 그 밖의 값(정렬 등)만 있으면 홈이다 (#1122). */
function Index() {
  const [params] = useSearchParams();
  if (params.has('board') || params.has('page') || params.has('status')) {
    const q = new URLSearchParams();
    for (const k of ['board', 'status', 'page']) {
      const v = params.get(k);
      if (v !== null) q.set(k, v);
    }
    return <Navigate to={`/boards?${q.toString()}`} replace />;
  }
  return <HomePage />;
}

/** 화면마다 주소를 갖는다 — 홈 `/` (#1122) · 게시판 목록 `/boards` · 글 `/posts/:id` · 쓰기 `/write` (#1070) · 고치기 `/posts/:id/edit` (#1115) · 내 정보 `/profile` (#1112) · 관리자 `/admin` (#1114) · 알림 `/alerts` (#1120) · 검색 `/search` (#1124) · 로그인 `/login` · 가입 `/signup` (#1071). 앞의 여럿은 로그인해야 열린다. */
export default function App() {
  return (
    <Routes>
      <Route path="login" element={<LoginPage />} />
      <Route path="signup" element={<SignupPage />} />
      <Route element={<RequireAuth />}>
        <Route element={<Layout />}>
          <Route index element={<Index />} />
          <Route path="boards" element={<PostListPage />} />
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
