// 세션이 끝난 채 「등록」을 눌러 401 이 왔을 때 쓰던 글을 메모리에만 잠깐 둔다 (#1071). 고른 게시판도 함께 담는다 (#1113).
// 브라우저 저장소에는 쓰지 않는다 — 새로 고치면 사라진다. 같은 회원이 다시 로그인하면 되살리고, 다른 회원이면 버린다.
// postId — 고치던 글의 번호(새 글이면 null). 같은 회원이 같은 글을 다시 열 때만 되살린다 (#1115).
// photos — 그때 올려 둔 사진(번호째 · #1118). photosLost — 올리는 중이라 담지 못한 사진이 있었다.
type Draft = {
  loginId: string;
  postId?: number | null;
  boardId: number | null;
  title: string;
  content: string;
  photos?: { id: number; url: string; attached: boolean }[];
  photosLost?: boolean;
  /** 등록 요청이 시간 초과로 끝났다 — 올라갔는지 모른다. 되살릴 때 「먼저 확인」을 함께 보인다 (#1243) */
  unsure?: boolean;
};
// 글마다 한 칸(#1287) — 새 글은 null. 다른 글의 「수정」이 맡긴 새 글을 덮거나 지우지 않는다.
const drafts = new Map<number | null, Draft>();
// 스스로 로그아웃한 뒤에는 맡기지 않는다 — 로그아웃으로 내려가는 글쓰기 화면이 방금 지운 것을 다시 맡기지 못하게 (#1287)
let closed = false;

export const saveDraft = (d: Draft) => {
  if (!closed) drafts.set(d.postId ?? null, d);
};
/** 같은 회원 · 같은 글(postId — 새 글은 null)의 것만 돌려준다(지우지는 않는다 — 지우기는 clearDraft). */
export const peekDraft = (loginId: string, postId: number | null = null): Draft | null => {
  const d = drafts.get(postId);
  return d && d.loginId === loginId ? d : null;
};
export const clearDraft = (postId: number | null = null) => {
  drafts.delete(postId);
};
/** 스스로 로그아웃하면 맡긴 글을 모두 버린다 — 다시 로그인할 때까지 새로 맡기지도 않는다. */
export const forgetDrafts = () => {
  drafts.clear();
  notes.clear(); // 내 정보 · 댓글 · 답글 · 신고에 맡긴 것도 (#1354)
  closed = true;
};
/** 로그인했을 때 — 다른 회원이 맡긴 글은 버리고, 다시 맡길 수 있게 한다. */
export const dropDraftExcept = (loginId: string) => {
  closed = false;
  for (const [k, d] of drafts) if (d.loginId !== loginId) drafts.delete(k);
};

// ---- 쓰던 짧은 것 (#1243) — 내 정보 · 댓글 · 답글 · 신고 내용 ----
// 위 글쓰기 되살림과 같은 규칙: 메모리에만 두고(새로 고치면 사라진다) 같은 회원이 다시 로그인하면 되살리고, 다른 회원이 로그인하면 버린다.
// key 로 나눠 두어 글마다 · 답글마다 · 신고 대상마다 섞이지 않는다. 비밀번호 같은 칸은 부르는 쪽이 넘기지 않는다.
const notes = new Map<string, { loginId: string; value: unknown }>();

export const saveNote = (loginId: string, key: string, value: unknown) => {
  if (!closed) notes.set(key, { loginId, value }); // 스스로 로그아웃한 뒤에는 맡기지 않는다 (#1354)
};
/** 같은 회원이 맡긴 것만 돌려준다(지우지는 않는다 — 지우기는 dropNote). */
export const peekNote = <T>(loginId: string, key: string): T | null => {
  const n = notes.get(key);
  return n && n.loginId === loginId ? (n.value as T) : null;
};
export const dropNote = (key: string) => {
  notes.delete(key);
};
/** 다른 회원이 로그인했으면 앞 회원이 맡긴 것은 버린다. */
export const dropNotesExcept = (loginId: string) => {
  for (const [k, n] of notes) if (n.loginId !== loginId) notes.delete(k);
};

// ---- 로그인이 풀릴 때 한 곳에서 맡기기 (#1243) ----
// 401 은 어떤 요청에서든 날 수 있다(사진 고르기 · 공감 · 정렬 · 저장 · 삭제 · 탭 …). 요청마다 넣지 않고, 화면이 쓰던 것을 맡기는 함수를 등록해 두면
// 로그인이 풀려 화면이 내려가기 직전(AuthProvider 의 401 처리)에 모두 부른다. 부른 쪽은 지금 쓰던 값을 saveNote 로 맡긴다 — 비밀번호 칸은 맡기지 않는다.
const rescuers = new Set<() => void>();
export const addRescue = (fn: () => void) => {
  rescuers.add(fn);
  return () => {
    rescuers.delete(fn);
  };
};
export const runRescues = () => {
  for (const fn of [...rescuers]) {
    try {
      fn();
    } catch {
      // 하나가 실패해도 나머지는 맡긴다
    }
  }
};
