export type Post = {
  id: number;
  title: string;
  content: string;
  author: string;
  createdAt: string;
  boardId: number;
  boardName: string;
  /** 조회 수 (#1115) */
  viewCount: number;
  /** 글 한 건을 받았을 때만 — 지금 회원이 쓴 글인가(수정 · 삭제 단추를 보일지 · 막는 것은 서버). 목록에는 없다. */
  mine?: boolean;
  /** 글 한 건을 받았을 때만 — 글쓴이가 쓴 글 수 */
  authorPostCount?: number;
  /** 글 한 건을 받았을 때만 — 붙은 사진 (#1118). 목록에는 장수(imageCount)만 온다. */
  images?: ImageRef[];
  /** 목록에서만 — 붙은 사진 수 (#1118) */
  imageCount?: number;
  /** 글쓴이의 프로필 사진 주소 (#1118) — 없으면 기본 아이콘 */
  authorPhoto?: string | null;
  /** 질문 게시판의 「해결」 표시 (#1117) */
  solved: boolean;
  /** 지우지 않은 댓글 수(대댓글 포함) · 답변 수(글쓴이가 아닌 사람의 최상위 댓글) (#1117) */
  commentCount: number;
  answerCount: number;
  /** 공감(LIKE) 수 (#1116) — 목록 · 한 건 모두. 도움돼요 · 재밌어요는 세지 않는다 */
  likeCount: number;
  /** 글 한 건을 받았을 때만 — 도움돼요 · 재밌어요 수와 지금 회원이 고른 반응 (#1121) */
  helpfulCount?: number;
  funnyCount?: number;
  myReaction?: ReactionKind | null;
  /** 글 한 건을 받았을 때만 — 글쓴이가 받은 공감(LIKE) 수 */
  authorLikeCount?: number;
};

/** 올려 둔 사진 한 장 (#1118) — 번호는 글 · 내 정보를 저장할 때 다시 보낸다. */
export type ImageRef = { id: number; url: string };

/** 글 반응 세 가지 (#1121) — 공감 · 도움돼요 · 재밌어요 */
export type ReactionKind = 'LIKE' | 'HELPFUL' | 'FUNNY';

/** 반응 고르기 · 취소 응답 (#1116 · #1121) — 내 반응(없으면 null)과 종류별 개수 */
export type ReactionState = { myReaction: ReactionKind | null; likeCount: number; helpfulCount: number; funnyCount: number };

/** 게시판 (#1113). writable — 지금 회원이 글을 쓸 수 있는지(막는 것은 서버). 숨긴 게시판은 오지 않는다. */
export type Board = { id: number; name: string; writable: boolean; adminOnly: boolean; intro: string };

/** 글 목록 한 페이지 (#134). page 는 0부터. */
export type PostPage = {
  content: Post[];
  totalElements: number;
  totalPages: number;
  page: number;
  size: number;
};

export const PAGE_SIZE = 10;

/** 글쓰기 요청 — 작성자는 서버가 로그인한 회원의 닉네임으로 채운다 (#1071). */
export type NewPost = Pick<Post, 'title' | 'content' | 'boardId'> & {
  /** 붙일 사진 번호(순서 그대로 · 최대 3장). 고치기에서 안 보내면 사진은 그대로 (#1118). */
  imageIds?: number[];
};

/** 로그인한 회원 (#1071). admin — 관리자 화면 · 메뉴를 보일지(읽기용 · 막는 것은 서버 · #1114). */
export type Member = { loginId: string; nickname: string; bio: string; admin?: boolean; /** 프로필 사진 주소 (#1118) — 없으면 기본 아이콘 */ photo?: string };

const OFFLINE = '서버에 연결할 수 없습니다';

/** 서버가 오류로 답한 경우 — 화면이 404(없는 글)와 그 밖을 나눠 보여 준다 (#1070). */
export class ApiError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}


// 로그인 · 로그아웃마다 올라가는 번호 (#1071). 요청을 보낸 때의 번호가 지금과 다르면 그 결과(늦게 온 /me 응답 · 401)는
// 새 로그인 상태를 덮지 않는다.
let authGen = 0;
export const currentAuthGen = () => authGen;
export const bumpAuthGen = () => ++authGen;

// 세션이 끝나 401 이 오면 로그인 화면으로 보내도록 알린다 (#1071) — 받는 쪽은 AuthProvider. gen 은 요청을 보낸 때의 번호.
let onUnauthorized: (gen: number) => void = () => {};
export const setUnauthorizedHandler = (fn: (gen: number) => void) => {
  onUnauthorized = fn;
};

/** 서버가 내려 준 XSRF-TOKEN 쿠키 값 — 쓰기 요청의 X-XSRF-TOKEN 머리글로 되돌려 보낸다 (요청 위조 방어). */
function xsrfToken(): string | null {
  const m = document.cookie.match(/(?:^|;\s*)XSRF-TOKEN=([^;]*)/);
  return m ? decodeURIComponent(m[1]) : null;
}

async function call<T>(path: string, init?: RequestInit): Promise<T> {
  const gen = authGen;
  const method = (init?.method ?? 'GET').toUpperCase();
  // 사진 올리기(FormData)는 브라우저가 경계 문자열이 든 Content-Type 을 직접 붙인다
  const headers: Record<string, string> = init?.body instanceof FormData ? {} : { 'Content-Type': 'application/json' };
  if (method !== 'GET' && method !== 'HEAD') {
    // 쿠키가 아직 없으면(처음 열자마자 · 쿠키를 지운 뒤) 한 번 받아 온다 — 응답 코드는 보지 않는다
    if (!xsrfToken()) await fetch('/api/auth/me').catch(() => undefined);
    const t = xsrfToken();
    if (t) headers['X-XSRF-TOKEN'] = t;
  }
  // 응답을 못 받으면 브라우저 원문 오류 대신 안내한다 (#554)
  const res = await fetch(path, { ...init, headers }).catch(() => {
    throw new Error(OFFLINE);
  });
  if (!res.ok) {
    // 서버 안내 문구가 있으면 보여 준다 (#133 · 예: 「제목은 100자 이하로 입력하세요」)
    const body = await res.json().catch(() => null);
    // JSON 이 아닌 5xx 는 서버 앞단(프록시 등)이 서버에 못 닿은 응답으로 본다 (#554)
    if (res.status >= 500 && body === null) throw new Error(OFFLINE);
    // 로그인 중에 온 401 은 세션이 끝난 것 — 로그인 시도 자체의 401(틀린 비밀번호)은 화면이 문구로 보인다
    if (res.status === 401 && path !== '/api/auth/login') onUnauthorized(gen);
    throw new ApiError(body?.message ?? `요청 실패 (${res.status})`, res.status);
  }
  return res.status === 204 ? (undefined as T) : res.json();
}

export const listBoards = () => call<Board[]>('/api/boards');
/** status — 질문 게시판에서만: waiting(해결 안 된 글 전부) · solved (#1117) */
export type QuestionStatus = 'waiting' | 'solved';
export const listPosts = (page = 0, size = PAGE_SIZE, board?: number, status?: QuestionStatus) =>
  call<PostPage>(`/api/posts?page=${page}&size=${size}${board === undefined ? '' : `&board=${board}`}${status ? `&status=${status}` : ''}`);
/** count=false 면 조회 수를 더하지 않는다 — 글 고치기 화면이 글을 불러올 때 (#1115). */
export const getPost = (id: number, count = true) => call<Post>(`/api/posts/${id}${count ? '' : '?count=false'}`);
export const createPost = (p: NewPost) => call<Post>('/api/posts', { method: 'POST', body: JSON.stringify(p) });
export const updatePost = (id: number, p: NewPost) => call<Post>(`/api/posts/${id}`, { method: 'PUT', body: JSON.stringify(p) });
export const reactPost = (id: number, kind: ReactionKind) =>
  call<ReactionState>(`/api/posts/${id}/reaction`, { method: 'PUT', body: JSON.stringify({ kind }) });
export const unreactPost = (id: number) => call<ReactionState>(`/api/posts/${id}/reaction`, { method: 'DELETE' });
export const deletePost = (id: number) => call<void>(`/api/posts/${id}`, { method: 'DELETE' });
/** 해결 표시 · 풀기 (#1117) — 글쓴이만 */
export const setSolved = (id: number, solved: boolean) =>
  call<Post>(`/api/posts/${id}/solved`, { method: 'PUT', body: JSON.stringify({ solved }) });
/** 질문 게시판 위 안내 띠의 숫자 (#1117) — firstAnswerMinutes 는 답 달린 글이 없으면 null */
export type AnswerStats = { total: number; solved: number; solvedPercent: number; firstAnswerMinutes: number | null };
export const answerStats = (board: number) => call<AnswerStats>(`/api/posts/answer-stats?board=${board}`);

/** 댓글 한 건 (#1117). 지운 댓글(deleted)은 내용 · 글쓴이가 비어 오고, 대댓글이 남아 있을 때만 온다. */
export type Comment = {
  id: number;
  parentId: number | null;
  author: string;
  postAuthor: boolean;
  mine: boolean;
  deleted: boolean;
  content: string;
  createdAt: string | null;
  /** 글쓴이의 프로필 사진 주소 (#1118) — 없으면 기본 아이콘 */
  authorPhoto?: string | null;
  /** 댓글 공감 (#1119) — 공감 수 · 내가 공감했는가 */
  likeCount: number;
  liked: boolean;
};
/** 댓글 공감 켜기 · 취소 응답 (#1119) — 글 공감(LikeState)과 따로 둔다 */
export type CommentLikeState = { liked: boolean; likeCount: number };
export const COMMENT_MAX = 300;
export const listComments = (postId: number) => call<Comment[]>(`/api/posts/${postId}/comments`);
export const createComment = (postId: number, content: string, parentId?: number) =>
  call<Comment>(`/api/posts/${postId}/comments`, { method: 'POST', body: JSON.stringify({ content, parentId }) });
export const likeComment = (id: number) => call<CommentLikeState>(`/api/comments/${id}/like`, { method: 'PUT' });
export const unlikeComment = (id: number) => call<CommentLikeState>(`/api/comments/${id}/like`, { method: 'DELETE' });
export const deleteComment = (id: number) => call<void>(`/api/comments/${id}`, { method: 'DELETE' });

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

/** 사진 올리기 (#1118) — 임시로 올려 두고, 글 · 내 정보를 저장할 때 번호로 붙인다. signal 로 중간에 취소할 수 있다. */
export const uploadImage = (file: File, kind: 'post' | 'profile', signal?: AbortSignal) => {
  const body = new FormData();
  body.append('file', file);
  body.append('kind', kind);
  return call<ImageRef>('/api/uploads', { method: 'POST', body, signal });
};
/** 아직 쓰지 않은 내 임시 사진을 버린다 (#1118). 이미 쓰는 사진이면 서버가 거절한다. */
export const discardUpload = (id: number) => call<void>(`/api/uploads/${id}`, { method: 'DELETE' });

/** 관리자 게시판 관리 (#1114) — 숨긴 게시판도 오고, postCount 는 숨긴 것도 센다. */
export type AdminBoard = { id: number; name: string; postCount: number; hidden: boolean; adminOnly: boolean };
export const adminBoards = () => call<AdminBoard[]>('/api/admin/boards');
export const addAdminBoard = (name: string) =>
  call<AdminBoard>('/api/admin/boards', { method: 'POST', body: JSON.stringify({ name }) });
/** 숨김 여부를 정해서 보낸다(켜고 끄기가 아님) — 빠르게 두 번 눌러도 같은 결과. */
export const setBoardHidden = (id: number, hidden: boolean) =>
  call<AdminBoard>(`/api/admin/boards/${id}/hidden`, { method: 'PUT', body: JSON.stringify({ hidden }) });
