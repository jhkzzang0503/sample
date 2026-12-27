import { call } from './http';

/** 올려 둔 사진 한 장 (#1118) — 번호는 글 · 내 정보를 저장할 때 다시 보낸다. */
export type ImageRef = { id: number; url: string };

/** 사진 올리기 (#1118) — 임시로 올려 두고, 글 · 내 정보를 저장할 때 번호로 붙인다. signal 로 중간에 취소할 수 있다. */
export const uploadImage = (file: File, kind: 'post' | 'profile', signal?: AbortSignal) => {
  const body = new FormData();
  body.append('file', file);
  body.append('kind', kind);
  return call<ImageRef>('/api/uploads', { method: 'POST', body, signal });
};
/** 아직 쓰지 않은 내 임시 사진을 버린다 (#1118). 이미 쓰는 사진이면 서버가 거절한다. */
export const discardUpload = (id: number) => call<void>(`/api/uploads/${id}`, { method: 'DELETE' });
