import { useCallback, useEffect, useRef, useState, type ChangeEvent } from 'react';
import { createPortal } from 'react-dom';
import { ApiError, discardUpload, uploadImage, type ImageRef } from '@/api';
import { PHOTO_ACCEPT, PHOTO_MAX, checkPhotoFile } from '@/lib/photo';

export type PhotoItem = {
  key: string;
  /** 서버에 올라간 사진 번호 — 올리는 중에는 없다 */
  id?: number;
  url: string;
  /** 올린 뒤 서버가 알려 준 주소(화면에는 올리는 동안 쓰던 미리보기를 계속 쓴다) */
  server?: string;
  state: 'uploading' | 'ready';
  /** 이미 글에 붙어 있던 사진(고치기) — 빼도 서버에 따로 버리라고 하지 않는다(저장할 때 빠진다) */
  attached: boolean;
  ctrl?: AbortController;
  /** 고른 파일을 바로 보여 주려고 만든 주소 — 쓰고 나면 풀어 준다 */
  local?: string;
};

/** 되살리려고 담아 두는 사진 한 장 (#1118) — url 은 서버 주소(올린 직후의 미리보기 blob 은 못 쓴다). */
export type SavedPhoto = { id: number; url: string; attached: boolean };

const noop = () => undefined;

/** 새로 올린(아직 글에 안 붙은) 사진을 서버에서 버린다. */
const discardNew = (items: PhotoItem[]) => {
  for (const it of items) if (it.state === 'ready' && it.id !== undefined && !it.attached) discardUpload(it.id).catch(noop);
};

/**
 * 글에 붙일 사진 목록 (#1118). 고르면 바로 올리고(저장 전 임시), 글을 저장할 때 번호(ids)로 붙인다.
 * - 올리는 중에 뺐거나 화면을 떠나면 요청을 끊고, 이미 올라간 것은 서버에 버리라고 한다.
 * - 늦게 온 응답은 이미 뺀 사진이면 버리고 목록에 되살리지 않는다.
 * - 저장하지 않고 떠나면 새로 올린 사진을 버린다. 단 저장 요청이 나가 있는 동안(beginSave ~ endSave)에는 버리지 않는다 —
 *   그 사진을 서버가 글에 붙이는 중일 수 있다. 저장이 실패로 확인된 뒤에만(endSave(false)) 버린다.
 * - 세션이 끝나(401) 쓰던 글을 되살릴 때는 사진을 버리지 않고(keep) 번호째 담아 두었다가 되살린다(snapshot · restore).
 */
export function usePhotos(onSessionEnd?: (lostUpload: boolean) => void) {
  const [items, setItems] = useState<PhotoItem[]>([]);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const ref = useRef<PhotoItem[]>([]);
  // 세션이 끝나(401) 로그인 화면으로 가게 될 때 부르는 곳 — 쓰던 글을 맡기게 한다 (#1118)
  const endRef = useRef(onSessionEnd);
  endRef.current = onSessionEnd;
  const sessionEnded = (e: unknown, lostUpload: boolean) => {
    if (e instanceof ApiError && e.status === 401) endRef.current?.(lostUpload);
  };
  const removed = useRef(new Set<string>());
  const seq = useRef(0);
  const saved = useRef(false); // 저장이 끝났다 — 올린 사진은 이제 글의 것
  const kept = useRef(false); // 되살리려고 맡겨 둔다 — 버리지 않는다
  const saving = useRef(false); // 저장 요청이 나가 있다
  const mounted = useRef(true);
  const timer = useRef<number | undefined>(undefined);

  // 목록은 ref 가 먼저 바뀌고 화면은 따라온다 — 연달아 골라도 한도 계산이 어긋나지 않게
  const commit = useCallback((fn: (prev: PhotoItem[]) => PhotoItem[]) => {
    ref.current = fn(ref.current);
    setItems(ref.current);
  }, []);

  const leave = useRef<number | undefined>(undefined);
  useEffect(() => {
    mounted.current = true;
    window.clearTimeout(leave.current); // 개발 모드의 「떠났다 바로 다시 붙임」 · 잠깐 다시 그려진 경우 — 버리기를 취소한다
    return () => {
      mounted.current = false;
      window.clearTimeout(timer.current);
      for (const it of ref.current) {
        if (it.state === 'uploading') it.ctrl?.abort();
      }
      // 바로 버리지 않고 잠깐 기다린다 — 곧바로 다시 붙으면(위) 취소된다. 저장 중이면 결과가 나온 뒤(endSave)에 정한다
      leave.current = window.setTimeout(() => {
        if (saved.current || kept.current || saving.current) return;
        discardNew(ref.current);
        for (const it of ref.current) if (it.local) URL.revokeObjectURL(it.local);
      }, 300);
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
  /** 되살리기 — 세션이 끝나기 전에 담아 둔 사진(올려 둔 임시 사진 번호째). */
  const restore = useCallback(
    (list: SavedPhoto[]) => commit(() => list.map((p) => ({ key: `${p.attached ? 'a' : 'r'}${p.id}`, id: p.id, url: p.url, state: 'ready' as const, attached: p.attached }))),
    [commit],
  );

  const add = (files: File[]) => {
    if (saving.current) return;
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
          commit((p) => p.map((i) => (i.key === key ? { ...i, id: r.id, server: r.url, state: 'ready', ctrl: undefined } : i)));
        })
        .catch((e: Error) => {
          if (removed.current.has(key) || !mounted.current) return;
          commit((p) => p.filter((i) => i.key !== key));
          URL.revokeObjectURL(local);
          setError(e.message);
          sessionEnded(e, true); // 올리던 사진은 못 담는다 — 되살릴 때 「다시 넣어 주세요」
        });
    }
  };

  const remove = (key: string) => {
    if (saving.current) return; // 저장 중에는 빼지 않는다 — 보낸 목록과 어긋난다
    const it = ref.current.find((i) => i.key === key);
    if (!it) return;
    removed.current.add(key);
    if (it.state === 'uploading') it.ctrl?.abort();
    else if (it.id !== undefined && !it.attached) discardUpload(it.id).catch((e) => sessionEnded(e, false));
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
    restore,
    /** 저장 요청을 보내기 직전 — 이 사이에는 화면을 떠나도 사진을 버리지 않는다. */
    beginSave: () => {
      saving.current = true;
    },
    /** 저장 요청이 끝났다. 성공이면 올린 사진은 글의 것. 실패(401 은 keep 한 경우)로 이미 화면을 떠났으면 이제 버린다. */
    endSave: (ok: boolean) => {
      saving.current = false;
      if (ok) saved.current = true;
      else if (!mounted.current && !kept.current) discardNew(ref.current);
    },
    /** 세션이 끝나 쓰던 글을 되살릴 것이다 — 사진을 버리지 않는다. */
    keep: () => {
      kept.current = true;
    },
    /** 되살리려고 담는 모습 — 올려 둔 것만(올리는 중이던 것은 lost). */
    snapshot: (lostUpload = false): { photos: SavedPhoto[]; lost: boolean } => ({
      photos: ref.current.filter((i) => i.state === 'ready' && i.id !== undefined).map((i) => ({ id: i.id as number, url: i.server ?? i.url, attached: i.attached })),
      lost: lostUpload || ref.current.some((i) => i.state === 'uploading'),
    }),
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
        <span className="font-bold">
          사진 {photos.items.length} / {PHOTO_MAX}
        </span>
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
              disabled={disabled}
              onClick={() => photos.remove(p.key)}
              className="absolute right-0 top-0 inline-flex size-11 items-center justify-center disabled:opacity-40"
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
      {photos.notice &&
        // 카드(흐림 효과가 걸린 상자) 안에 두면 「화면 아래」 기준이 카드로 바뀌어 갇힌다 — 문서 맨 바깥에 그린다
        createPortal(
          <div role="status" className="toast pointer-events-none fixed inset-x-0 bottom-[calc(2.25rem+var(--dock))] z-50 flex justify-center px-4">
            <span className="rounded-[14px] bg-ink/90 px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,0.25)]">{photos.notice}</span>
          </div>,
          document.body,
        )}
    </div>
  );
}
