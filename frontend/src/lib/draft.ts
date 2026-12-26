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
};
let draft: Draft | null = null;

export const saveDraft = (d: Draft) => {
  draft = d;
};
/** 같은 회원 · 같은 글(postId — 새 글은 null)의 것만 돌려준다(지우지는 않는다 — 지우기는 clearDraft). */
export const peekDraft = (loginId: string, postId: number | null = null): Draft | null =>
  draft && draft.loginId === loginId && (draft.postId ?? null) === postId ? draft : null;
export const clearDraft = () => {
  draft = null;
};
/** 다른 회원이 로그인했으면 앞 회원의 글은 버린다. */
export const dropDraftExcept = (loginId: string) => {
  if (draft && draft.loginId !== loginId) draft = null;
};

// ---- 쓰던 짧은 것 (#1243) — 내 정보 · 댓글 · 답글 · 신고 내용 ----
// 위 글쓰기 되살림과 같은 규칙: 메모리에만 두고(새로 고치면 사라진다) 같은 회원이 다시 로그인하면 되살리고, 다른 회원이 로그인하면 버린다.
// key 로 나눠 두어 글마다 · 답글마다 · 신고 대상마다 섞이지 않는다. 비밀번호 같은 칸은 부르는 쪽이 넘기지 않는다.
const notes = new Map<string, { loginId: string; value: unknown }>();

export const saveNote = (loginId: string, key: string, value: unknown) => {
  notes.set(key, { loginId, value });
};
/** 같은 회원이 맡긴 것만 돌려준다(지우지는 않는다 — 지우기는 dropNote). */
export const peekNote = <T,>(loginId: string, key: string): T | null => {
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
