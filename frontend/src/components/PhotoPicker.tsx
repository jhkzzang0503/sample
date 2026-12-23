import { useCallback, useEffect, useRef, useState, type ChangeEvent } from 'react';
import { discardUpload, uploadImage, type ImageRef } from '@/api';
import { PHOTO_ACCEPT, PHOTO_MAX, checkPhotoFile } from '@/lib/photo';

export type PhotoItem = {
  key: string;
  /** 서버에 올라간 사진 번호 — 올리는 중에는 없다 */
  id?: number;
  url: string;
  state: 'uploading' | 'ready';
  /** 이미 글에 붙어 있던 사진(고치기) — 빼도 서버에 따로 버리라고 하지 않는다(저장할 때 빠진다) */
  attached: boolean;
  ctrl?: AbortController;
  /** 고른 파일을 바로 보여 주려고 만든 주소 — 쓰고 나면 풀어 준다 */
  local?: string;
};

const noop = () => undefined;

/**
 * 글에 붙일 사진 목록 (#1118). 고르면 바로 올리고(저장 전 임시), 글을 저장할 때 번호(ids)로 붙인다.
 * - 올리는 중에 뺐거나 화면을 떠나면 요청을 끊고, 이미 올라간 것은 서버에 버리라고 한다.
 * - 늦게 온 응답은 이미 뺀 사진이면 버리고 목록에 되살리지 않는다.
 * - 저장하지 않고 떠나면(markSaved 전) 새로 올린 사진을 버린다.
 */
export function usePhotos() {
  const [items, setItems] = useState<PhotoItem[]>([]);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const ref = useRef<PhotoItem[]>([]);
  const removed = useRef(new Set<string>());
  const seq = useRef(0);
  const saved = useRef(false);
  const mounted = useRef(true);
  const timer = useRef<number | undefined>(undefined);

  // 목록은 ref 가 먼저 바뀌고 화면은 따라온다 — 연달아 골라도 한도 계산이 어긋나지 않게
  const commit = useCallback((fn: (prev: PhotoItem[]) => PhotoItem[]) => {
    ref.current = fn(ref.current);
    setItems(ref.current);
  }, []);

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
      window.clearTimeout(timer.current);
      if (saved.current) return;
      for (const it of ref.current) {
        if (it.state === 'uploading') it.ctrl?.abort();
        else if (it.id !== undefined && !it.attached) discardUpload(it.id).catch(noop);
        if (it.local) URL.revokeObjectURL(it.local);
      }
    };
  }, []);

  const say = (m: string) => {
    setNotice(m);
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setNotice(''), 2200);
  };

  /** 고치기 — 글에 이미 붙어 있는 사진으로 시작한다. */
  const load = useCallback(
    (images: ImageRef[]) => commit(() => images.map((im) => ({ key: `a${im.id}`, id: im.id, url: im.url, state: 'ready' as const, attached: true }))),
    [commit],
  );

  const add = (files: File[]) => {
    setError('');
    const room = PHOTO_MAX - ref.current.length;
    if (files.length > room) say(`사진은 ${PHOTO_MAX}장까지 넣을 수 있어요`);
    for (const f of files.slice(0, Math.max(room, 0))) {
      const bad = checkPhotoFile(f);
      if (bad) {
        setError(bad);
        continue;
      }
      const key = `n${++seq.current}`;
      const ctrl = new AbortController();
      const local = URL.createObjectURL(f);
      commit((p) => [...p, { key, url: local, local, state: 'uploading', attached: false, ctrl }]);
      if (ref.current.length === PHOTO_MAX) say(`사진은 ${PHOTO_MAX}장까지 넣을 수 있어요`);
      uploadImage(f, 'post', ctrl.signal)
        .then((r) => {
          if (removed.current.has(key) || !mounted.current) {
            discardUpload(r.id).catch(noop); // 그 사이 뺐거나 떠났다 — 올라간 것은 버린다
            return;
          }
          commit((p) => p.map((i) => (i.key === key ? { ...i, id: r.id, state: 'ready', ctrl: undefined } : i)));
        })
        .catch((e: Error) => {
          if (removed.current.has(key) || !mounted.current) return;
          commit((p) => p.filter((i) => i.key !== key));
          URL.revokeObjectURL(local);
          setError(e.message);
        });
    }
  };

  const remove = (key: string) => {
    const it = ref.current.find((i) => i.key === key);
    if (!it) return;
    removed.current.add(key);
    if (it.state === 'uploading') it.ctrl?.abort();
    else if (it.id !== undefined && !it.attached) discardUpload(it.id).catch(noop);
    if (it.local) URL.revokeObjectURL(it.local);
    setError('');
    commit((p) => p.filter((i) => i.key !== key));
  };

  return {
    items,
    error,
    notice,
    uploading: items.some((i) => i.state === 'uploading'),
    ids: items.filter((i) => i.id !== undefined).map((i) => i.id as number),
    add,
    remove,
    load,
    /** 글이 저장됐다 — 화면을 떠나도 올린 사진을 버리지 않는다. */
    markSaved: () => {
      saved.current = true;
    },
  };
}

const IMG_ICON = (
  <svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#5b5bf7" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
    <rect x="3" y="5" width="18" height="14" rx="3" />
    <circle cx="9" cy="10" r="1.6" />
    <path d="M21 16l-5-5-8 8" />
  </svg>
);

/** 확정 시안의 사진 칸 — 「사진 n / 3」 · 116px 썸네일 + 빼기 단추(44px 눌림 영역) · 점선 「사진 넣기」. */
export function PhotoPicker({ photos, disabled }: { photos: ReturnType<typeof usePhotos>; disabled?: boolean }) {
  const input = useRef<HTMLInputElement>(null);
  const pick = (e: ChangeEvent<HTMLInputElement>) => {
    photos.add(Array.from(e.target.files ?? []));
    e.target.value = ''; // 같은 파일을 다시 골라도 알려 주도록
  };
  return (
    <div className="flex flex-col gap-2">
      <div className="flex justify-between gap-3 text-sm">
        <span className="font-bold">사진 {photos.items.length} / {PHOTO_MAX}</span>
        <span className="text-[#5a6472]">jpg · png · webp, 한 장에 5MB까지</span>
      </div>
      <div className="flex flex-wrap gap-2.5">
        {photos.items.map((p, i) => (
          <div key={p.key} className="pop relative size-[116px] overflow-hidden rounded-[18px] bg-ink/5">
            <img src={p.url} alt={`넣은 사진 ${i + 1}`} className={`size-full object-cover ${p.state === 'uploading' ? 'opacity-50' : ''}`} />
            {p.state === 'uploading' && (
              <span role="status" className="absolute inset-x-0 bottom-2 text-center text-xs font-bold text-ink">
                올리는 중…
              </span>
            )}
            <button
              type="button"
              aria-label="사진 빼기"
              onClick={() => photos.remove(p.key)}
              className="absolute right-0 top-0 inline-flex size-11 items-center justify-center"
            >
              <span className="inline-flex size-7 items-center justify-center rounded-full bg-ink/75">
                <svg aria-hidden="true" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round">
                  <path d="M6 6l12 12M18 6L6 18" />
                </svg>
              </span>
            </button>
          </div>
        ))}
        {photos.items.length < PHOTO_MAX && (
          <button
            type="button"
            disabled={disabled}
            onClick={() => input.current?.click()}
            className="flex size-[116px] flex-col items-center justify-center gap-2 rounded-[18px] border-2 border-dashed border-ink/20 bg-white/60 text-[13px] font-bold text-[#4e5968] disabled:opacity-50"
          >
            {IMG_ICON}
            사진 넣기
          </button>
        )}
        <input ref={input} type="file" accept={PHOTO_ACCEPT} multiple hidden onChange={pick} />
      </div>
      {photos.error && (
        <span role="alert" className="text-[13px] font-bold text-[#b4232f]">
          {photos.error}
        </span>
      )}
      {photos.notice && (
        <div role="status" className="toast pointer-events-none fixed inset-x-0 bottom-9 z-20 flex justify-center">
          <span className="rounded-[14px] bg-ink/90 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,0.25)]">{photos.notice}</span>
        </div>
      )}
    </div>
  );
}
