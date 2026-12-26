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
  /** 글 한 건을 받았을 때만 — 지금 회원이 저장한 글인가 (#1126) */
  saved?: boolean;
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
// 사람이 한 요청이 성공했다 (#1120) — 알림 확인이 401 로 멈춰 있었다면 다시 돌게 한다. 받는 쪽은 AlertsProvider.
let onHumanOk: () => void = () => {};
export const setHumanOkHandler = (fn: () => void) => {
  onHumanOk = fn;
};
export const setUnauthorizedHandler = (fn: (gen: number) => void) => {
  onUnauthorized = fn;
};

/** 서버가 내려 준 XSRF-TOKEN 쿠키 값 — 쓰기 요청의 X-XSRF-TOKEN 머리글로 되돌려 보낸다 (요청 위조 방어). */
function xsrfToken(): string | null {
  const m = document.cookie.match(/(?:^|;\s*)XSRF-TOKEN=([^;]*)/);
  return m ? decodeURIComponent(m[1]) : null;
}

/**
 * 요청마다 기다리는 시간 (#1243) — 서버가 응답하지 않아도 화면이 끝없이 기다리지 않게 한다.
 * 사진 올리기는 느린 망을 생각해 300초(5MB 를 초당 약 17KB 로도 올린다). 한계: 「멈춘 시간」이 아니라 「전체 시간」을 재므로 그보다 느린 망에서는 정상 진행 중이어도 끊긴다.
 */
export const REQUEST_TIMEOUT_MS = 15_000;
export const UPLOAD_TIMEOUT_MS = 300_000;

/**
 * 정한 시간 안에 응답이 오지 않았다 (#1243). write — 서버에 쓰는 요청(POST · PUT · DELETE)이면 서버가 이미 처리했는지 알 수 없다 —
 * 자동으로 다시 보내지 않고, 화면이 「올라갔을 수 있으니 확인」으로 안내한다.
 */
export class TimeoutError extends Error {
  constructor(readonly write: boolean) {
    super(write ? '서버 응답이 늦어요. 처리됐을 수 있으니 확인한 뒤 다시 해 주세요' : '서버가 응답하지 않아요. 잠시 뒤 다시 해 주세요');
  }
}

/** background — 화면이 스스로 보내는 확인(알림 30초 확인 · #1120). 서버가 로그인 만료를 늘리지 않게 표시하고, 401 이 와도 로그인 화면으로 옮기지 않는다. */
async function call<T>(path: string, init?: RequestInit, background = false): Promise<T> {
  const gen = authGen;
  const method = (init?.method ?? 'GET').toUpperCase();
  const write = method !== 'GET' && method !== 'HEAD';
  // 시간 제한 — 넘으면 요청을 끊는다. 부르는 쪽이 준 signal(검색의 취소)도 함께 따른다.
  const ctrl = new AbortController();
  let timedOut = false;
  const timer = window.setTimeout(
    () => {
      timedOut = true;
      ctrl.abort();
    },
    init?.body instanceof FormData ? UPLOAD_TIMEOUT_MS : REQUEST_TIMEOUT_MS,
  );
  const outer = init?.signal;
  if (outer) {
    if (outer.aborted) ctrl.abort();
    else outer.addEventListener('abort', () => ctrl.abort(), { once: true });
  }
  try {
    // 사진 올리기(FormData)는 브라우저가 경계 문자열이 든 Content-Type 을 직접 붙인다
    const headers: Record<string, string> = init?.body instanceof FormData ? {} : { 'Content-Type': 'application/json' };
    if (background) headers['X-Background'] = 'poll';
    if (write) {
      // 쿠키가 아직 없으면(처음 열자마자 · 쿠키를 지운 뒤) 한 번 받아 온다 — 응답 코드는 보지 않는다
      if (!xsrfToken()) await fetch('/api/auth/me', { signal: ctrl.signal }).catch(() => undefined);
      const t = xsrfToken();
      if (t) headers['X-XSRF-TOKEN'] = t;
    }
    // 응답을 못 받으면 브라우저 원문 오류 대신 안내한다 (#554)
    const res = await fetch(path, { ...init, headers, signal: ctrl.signal }).catch(() => {
      throw new Error(OFFLINE);
    });
    if (!res.ok) {
      // 서버 안내 문구가 있으면 보여 준다 (#133 · 예: 「제목은 100자 이하로 입력하세요」)
      const body = await res.json().catch(() => null);
      // JSON 이 아닌 5xx 는 서버 앞단(프록시 등)이 서버에 못 닿은 응답으로 본다 (#554)
      if (res.status >= 500 && body === null) throw new Error(OFFLINE);
      // 로그인 중에 온 401 은 세션이 끝난 것 — 로그인 시도 자체의 401(틀린 비밀번호)은 화면이 문구로 보인다
      if (res.status === 401 && path !== '/api/auth/login' && !background) onUnauthorized(gen);
      throw new ApiError(body?.message ?? `요청 실패 (${res.status})`, res.status);
    }
    const out = res.status === 204 ? (undefined as T) : ((await res.json()) as T);
    if (!background) onHumanOk();
    return out;
  } catch (e) {
    // 시간이 지나서 끊긴 것만 시간 초과로 본다 — 부르는 쪽이 취소한 것은 그대로 던진다
    if (timedOut && !outer?.aborted && !(e instanceof ApiError)) throw new TimeoutError(write);
    throw e;
  } finally {
    window.clearTimeout(timer);
  }
}

export const listBoards = () => call<Board[]>('/api/boards');
/** status — 질문 게시판에서만: waiting(해결 안 된 글 전부) · solved (#1117) */
export type QuestionStatus = 'waiting' | 'solved';
export const listPosts = (page = 0, size = PAGE_SIZE, board?: number, status?: QuestionStatus) =>
  call<PostPage>(`/api/posts?page=${page}&size=${size}${board === undefined ? '' : `&board=${board}`}${status ? `&status=${status}` : ''}`);
/** 글 검색 (#1124) — field: all · title · content · author. board 가 없으면 전체 게시판. signal 로 이어진 요청을 취소한다. */
export const searchPosts = (a: { q: string; field: string; board?: number; page: number }, signal?: AbortSignal) =>
  call<PostPage>(
    `/api/posts/search?q=${encodeURIComponent(a.q)}&field=${a.field}&page=${a.page}&size=${PAGE_SIZE}${a.board === undefined ? '' : `&board=${a.board}`}`,
    { signal },
  );
/** count=false 면 조회 수를 더하지 않는다 — 글 고치기 화면이 글을 불러올 때 (#1115). */
export const getPost = (id: number, count = true) => call<Post>(`/api/posts/${id}${count ? '' : '?count=false'}`);
export const createPost = (p: NewPost) => call<Post>('/api/posts', { method: 'POST', body: JSON.stringify(p) });
export const updatePost = (id: number, p: NewPost) => call<Post>(`/api/posts/${id}`, { method: 'PUT', body: JSON.stringify(p) });
export const reactPost = (id: number, kind: ReactionKind) =>
  call<ReactionState>(`/api/posts/${id}/reaction`, { method: 'PUT', body: JSON.stringify({ kind }) });
export const unreactPost = (id: number) => call<ReactionState>(`/api/posts/${id}/reaction`, { method: 'DELETE' });
/** 글 저장 · 저장 취소 (#1126) — 같은 글을 또 보내도 결과가 같다 */
export const savePost = (id: number) => call<{ saved: boolean }>(`/api/posts/${id}/save`, { method: 'PUT' });
export const unsavePost = (id: number) => call<{ saved: boolean }>(`/api/posts/${id}/save`, { method: 'DELETE' });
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

/** 알림 한 건 (#1120). quote 는 인용할 글 — 댓글 · 답글이면 그 댓글, 공감이면 글 제목. 종류는 문자열이라 뒤 이슈가 더할 수 있다. */
export type Alert = {
  id: number;
  kind: 'COMMENT' | 'REPLY' | 'LIKE' | string;
  actor: string;
  actorPhoto?: string | null;
  postId: number;
  commentId: number | null;
  quote: string;
  createdAt: string;
  read: boolean;
};
/** 최근 알림(100건까지)과 안 읽은 개수 — 개수는 100 에서 멈춘다(화면은 99+). */
export type AlertList = { items: Alert[]; unread: number };
export const listAlerts = (background = false) => call<AlertList>('/api/alerts', undefined, background);
export const alertCount = (background = false) => call<{ unread: number }>('/api/alerts/count', undefined, background);
export const readAlert = (id: number) => call<void>(`/api/alerts/${id}/read`, { method: 'POST' });
export const readAllAlerts = () => call<void>('/api/alerts/read-all', { method: 'POST' });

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

/** 사진 올리기 (#1118) — 임시로 올려 두고, 글 · 내 정보를 저장할 때 번호로 붙인다. signal 로 중간에 취소할 수 있다. */
export const uploadImage = (file: File, kind: 'post' | 'profile', signal?: AbortSignal) => {
  const body = new FormData();
  body.append('file', file);
  body.append('kind', kind);
  return call<ImageRef>('/api/uploads', { method: 'POST', body, signal });
};
/** 아직 쓰지 않은 내 임시 사진을 버린다 (#1118). 이미 쓰는 사진이면 서버가 거절한다. */
export const discardUpload = (id: number) => call<void>(`/api/uploads/${id}`, { method: 'DELETE' });

// ---- 홈 (#1122) ----
/** 홈 글 카드 — 본문은 앞부분(preview)만 온다. myReaction 은 지금 회원이 고른 반응. */
export type HomeCard = {
  id: number;
  title: string;
  preview: string;
  boardId: number;
  boardName: string;
  author: string;
  authorPhoto: string | null;
  createdAt: string;
  viewCount: number;
  likeCount: number;
  commentCount: number;
  myReaction: ReactionKind | null;
};
/** 정렬 — 인기(최근 7일 공감 + 댓글 · 처음) · 최신 · 댓글 많은(최근 7일) */
export type HomeSort = 'popular' | 'latest' | 'comments';
export type Home = {
  boards: { id: number; name: string; count: number }[];
  notice: { id: number; title: string; author: string; createdAt: string } | null;
  /** 이번 주(월요일 0시부터) 내가 쓴 글 · 댓글, 그 글들이 받은 공감 */
  week: { posts: number; comments: number; likes: number };
  /** 오늘 올라온 글 · 댓글 */
  today: { posts: number; comments: number };
};
export const getHome = () => call<Home>('/api/home');
export const getHomePosts = (sort: HomeSort) => call<{ sort: HomeSort; posts: HomeCard[] }>(`/api/home/posts?sort=${sort}`);

/** 관리자 게시판 관리 (#1114) — 숨긴 게시판도 오고, postCount 는 숨긴 것도 센다. */
export type AdminBoard = { id: number; name: string; postCount: number; hidden: boolean; adminOnly: boolean };
export const adminBoards = () => call<AdminBoard[]>('/api/admin/boards');
export const addAdminBoard = (name: string) =>
  call<AdminBoard>('/api/admin/boards', { method: 'POST', body: JSON.stringify({ name }) });
/** 숨김 여부를 정해서 보낸다(켜고 끄기가 아님) — 빠르게 두 번 눌러도 같은 결과. */
export const setBoardHidden = (id: number, hidden: boolean) =>
  call<AdminBoard>(`/api/admin/boards/${id}/hidden`, { method: 'PUT', body: JSON.stringify({ hidden }) });

/** 신고 (#1127) — 사유는 코드로 보내고 글자는 화면이 붙인다(시안의 넷). 자세한 내용은 선택이며 200자까지 — 서버도 다시 본다. */
export const REPORT_REASONS = [
  { code: 'AD', label: '광고 · 도배' },
  { code: 'ABUSE', label: '욕설 · 비방' },
  { code: 'PRIVACY', label: '개인정보' },
  { code: 'ETC', label: '기타' },
] as const;
export type ReportReason = (typeof REPORT_REASONS)[number]['code'];
export const REPORT_DETAIL_MAX = 200;
const reportBody = (reason: ReportReason, detail: string) => JSON.stringify({ reason, detail: detail.trim() || undefined });
/** 이미 신고했으면 409 (ApiError.status) */
export const reportPost = (id: number, reason: ReportReason, detail: string) =>
  call<{ reported: boolean }>(`/api/posts/${id}/report`, { method: 'POST', body: reportBody(reason, detail) });
export const reportComment = (id: number, reason: ReportReason, detail: string) =>
  call<{ reported: boolean }>(`/api/comments/${id}/report`, { method: 'POST', body: reportBody(reason, detail) });

/** 관리자 신고 처리 (#1128) — 처리 상태는 정해서 보낸다(WAIT 기다림 · HIDE 숨김 · PASS 문제없음). 신고자는 오지 않는다. */
export type ReportStatus = 'WAIT' | 'HIDE' | 'PASS';
export type AdminReport = {
  id: number;
  kind: 'POST' | 'COMMENT';
  /** 글은 제목, 댓글은 내용 앞부분 — 신고할 때의 사본 */
  title: string;
  content: string;
  /** 댓글이면 그 댓글이 달린 글의 제목 */
  context: string | null;
  author: string;
  reason: string;
  detail: string | null;
  createdAt: string;
  status: ReportStatus;
  /** 글(댓글)이 아직 있는가 — 쓴 사람이 지웠으면 false (신고와 사본은 남는다) */
  available: boolean;
  /** 지금 볼 수 있는 글로 가는 번호 — 숨긴 · 지워진 것은 null */
  postId: number | null;
};
/** 관리자 목록 한 쪽 — 글 목록과 같은 모양(page 는 0부터). */
export type AdminPage<T> = { content: T[]; totalElements: number; totalPages: number; page: number; size: number };
/** open — 처리를 기다리는 신고 전체 수(쪽과 상관없이). 기다리는 것이 먼저(오래된 것부터), 처리한 것은 최신순으로 뒤에 온다. */
export type AdminReportPage = AdminPage<AdminReport> & { open: number };
export const adminReports = (page = 0) => call<AdminReportPage>(`/api/admin/reports?page=${page}&size=${PAGE_SIZE}`);
export const setReportStatus = (id: number, status: ReportStatus) =>
  call<{ done: boolean }>(`/api/admin/reports/${id}/status`, { method: 'PUT', body: JSON.stringify({ status }) });

export type AdminMember = { id: number; nickname: string; reportCount: number; suspended: boolean; admin: boolean; me: boolean };
/** q — 닉네임에 들어 있는 글자(비우면 전체). 신고를 많이 받은 순. */
export const adminMembers = (page = 0, q = '') =>
  call<AdminPage<AdminMember>>(`/api/admin/members?page=${page}&size=${PAGE_SIZE}&q=${encodeURIComponent(q)}`);
export const setMemberSuspended = (id: number, suspended: boolean) =>
  call<{ done: boolean }>(`/api/admin/members/${id}/suspended`, { method: 'PUT', body: JSON.stringify({ suspended }) });

export type AdminLogItem = { id: number; at: string; by: string; what: string; before: string | null; after: string | null };
export const adminLog = (page = 0) => call<AdminPage<AdminLogItem>>(`/api/admin/log?page=${page}&size=${PAGE_SIZE}`);
