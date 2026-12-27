import { FormEvent, useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { CircleAlert, Loader2, Lock } from 'lucide-react';
import { ApiError, currentAuthGen, discardUpload, updateProfile, uploadImage } from '@/api';
import { useAuth } from '@/lib/auth';
import { adminName, useAlerts } from '@/lib/alerts';
import { addRescue, dropNote, peekNote, saveNote } from '@/lib/draft';
import { BIO_MAX, countChars } from '@/lib/text';
import { PHOTO_ACCEPT, checkPhotoFile } from '@/lib/photo';
import { cn } from '@/lib/utils';
import { Avatar } from '@/components/Avatar';
import { CountBadge } from '@/components/AlertBell';
import { Field } from '@/components/Field';
import { MyActivity } from '@/components/MyActivity';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';

// 서버(ProfileRequest · ProfileRules)와 같은 규칙 — 서버가 다시 검증하니 여기는 빨리 알려 주기 위한 것.
// 넘치는 글은 말없이 자르지 않고 문구로 알린다.
const checkNick = (n: string) => (!n ? '닉네임을 적어 주세요' : /^[가-힣A-Za-z0-9_]{2,12}$/.test(n) ? '' : '닉네임은 한글 · 영문 · 숫자 · _ 로 2~12자여야 합니다');
const checkBio = (b: string) =>
  /[\p{Cc}\u2028\u2029]/u.test(b) ? '소개에는 줄바꿈이나 제어 문자를 쓸 수 없습니다' : countChars(b.trim()) > BIO_MAX ? `소개는 ${BIO_MAX}자 이하로 적어 주세요` : '';

// 시안의 카드 — 반투명 흰 바탕 · 흐림 · 둥근 24px. 시안의 내 아이콘 색(고정 그라데이션).
const CARD = '!rounded-3xl border-white/95 bg-white/80 p-5 backdrop-blur-[18px] backdrop-saturate-[1.4] xs:px-8 xs:py-[30px]';
const PROFILE_NOTE = 'profile';
const MY_AVATAR = 'bg-[linear-gradient(135deg,#ffd9a0,#ffb4c6)] text-[#7a3d00]';

/** 저장 전에 고른 사진 (#1118) — 「저장」을 눌러야 계정에 반영된다. new: 올려 둔 새 사진(id 는 올리기가 끝나면 생김) · remove: 기본 아이콘으로. */
type Pending = { kind: 'new'; url: string; id?: number } | { kind: 'remove' } | null;

/** 관리자 화면으로 가는 단추 + 처리할 신고 수 (#1363) */
function AdminEntry() {
  const { reports } = useAlerts();
  return (
    <Link
      to="/admin"
      aria-label={reports > 0 ? adminName('관리자 화면', reports) : undefined}
      className="relative inline-flex h-11 basis-full items-center justify-center gap-2 rounded-[14px] bg-ink/5 text-[15px] font-bold hover:bg-ink/10 xs:hidden"
    >
      <Lock size={16} aria-hidden="true" />
      관리자 화면
      <CountBadge n={reports} className="right-3 top-[13px]" />
    </Link>
  );
}

/** 내 정보 (#1112) — 보기 상태와 고치기 상태. 프로필 사진 전에는 기본 아이콘(닉네임 첫 글자)이 보인다. 아래에 내 활동(#1125). */
export default function ProfilePage() {
  const { member, setProfile, logout } = useAuth();
  // 고치다가 로그인이 끊겨(401) 맡겨 둔 닉네임 · 소개가 있으면(같은 회원일 때만) 고치기 상태로 되살린다 (#1243) — 메모리에만 있는 것
  const [kept] = useState(() => (member ? peekNote<{ nick: string; bio: string; photoLost: boolean }>(member.loginId, PROFILE_NOTE) : null));
  const [editing, setEditing] = useState(kept !== null);
  const [keptShown, setKeptShown] = useState(kept !== null); // 되살렸다는 안내 — 새로 고치기를 시작하면 내린다
  const [nick, setNick] = useState(kept?.nick ?? '');
  const [bio, setBio] = useState(kept?.bio ?? '');
  const [tried, setTried] = useState(false);
  const [nickServer, setNickServer] = useState('');
  const [general, setGeneral] = useState('');
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);
  const [outBusy, setOutBusy] = useState(false);
  const [outError, setOutError] = useState('');
  const [pend, setPend] = useState<Pending>(null);
  const [photoBusy, setPhotoBusy] = useState(false);
  const [photoMsg, setPhotoMsg] = useState('');
  const mounted = useRef(true);
  const timer = useRef<number | undefined>(undefined);
  const fileInput = useRef<HTMLInputElement>(null);
  const pendRef = useRef<Pending>(null); // 화면을 떠날 때 최신 값을 보려고
  const pickSeq = useRef(0); // 고른 차례 — 늦게 끝난 앞 올리기는 버린다
  const pickCtrl = useRef<AbortController | null>(null);
  const saving = useRef(false); // 저장 요청이 나가 있다 — 그 사이에는 화면을 떠나도 올려 둔 사진을 버리지 않는다
  pendRef.current = pend;
  // 로그인이 풀리면(저장 · 사진 고르기 · 내 활동 탭 · 어떤 요청의 401 이든) 고치던 닉네임 · 소개를 맡긴다 — 한 곳에서 (#1243). 사진은 되살리지 않는다(다시 골라야 한다).
  const live = useRef({ editing, nick, bio, loginId: member?.loginId });
  live.current = { editing, nick, bio, loginId: member?.loginId };
  useEffect(
    () =>
      addRescue(() => {
        const l = live.current;
        if (l.editing && l.loginId) saveNote(l.loginId, PROFILE_NOTE, { nick: l.nick, bio: l.bio, photoLost: pendRef.current !== null });
      }),
    [],
  );
  useEffect(() => {
    mounted.current = true;
    dropNote(PROFILE_NOTE); // 한 번 되살렸으면 더는 들고 있지 않는다
    return () => {
      mounted.current = false;
      window.clearTimeout(timer.current);
      pickCtrl.current?.abort();
      // eslint-disable-next-line react-hooks/exhaustive-deps -- pickSeq 는 화면 요소가 아니라 차례 번호다 — 떠날 때의 최신 값을 올려야 하므로 effect 안에서 복사하면 안 된다
      pickSeq.current++;
      const p = pendRef.current;
      // 저장하지 않고 떠났다 — 올려 둔 임시 사진은 버린다. 저장 요청이 나가 있으면 결과를 본 뒤에 정한다(submit)
      if (p?.kind === 'new') {
        URL.revokeObjectURL(p.url);
        if (p.id !== undefined && !saving.current) discardUpload(p.id).catch(() => undefined);
      }
    };
  }, []);

  /** 저장 전에 고른 사진을 놓는다 — 올려 둔 임시 사진이 있으면 버린다. */
  const dropPending = (p: Pending) => {
    if (p?.kind === 'new') {
      URL.revokeObjectURL(p.url);
      if (p.id !== undefined) discardUpload(p.id).catch(() => undefined);
    }
  };

  const pickPhoto = (e: React.ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0];
    e.target.value = '';
    if (!f) return;
    const bad = checkPhotoFile(f);
    setPhotoMsg(bad);
    if (bad) return;
    const seq = ++pickSeq.current;
    pickCtrl.current?.abort();
    const ctrl = new AbortController();
    pickCtrl.current = ctrl;
    const before = pendRef.current;
    dropPending(before);
    const local = URL.createObjectURL(f);
    setPend({ kind: 'new', url: local });
    setPhotoBusy(true);
    uploadImage(f, 'profile', ctrl.signal)
      .then((r) => {
        if (seq !== pickSeq.current || !mounted.current) {
          discardUpload(r.id).catch(() => undefined);
          return;
        }
        setPend({ kind: 'new', url: local, id: r.id });
      })
      .catch((err: Error) => {
        if (seq !== pickSeq.current || !mounted.current) return;
        URL.revokeObjectURL(local);
        setPend(before?.kind === 'remove' ? before : null); // 앞서 고른 새 사진은 이미 버렸으니 처음 상태로
        setPhotoMsg(err.message);
      })
      .finally(() => {
        if (seq === pickSeq.current && mounted.current) setPhotoBusy(false);
      });
  };

  /** 기본 아이콘으로 되돌린다 — 지금 쓰는 사진이 있으면 저장할 때 지워지고, 없으면 방금 고른 것만 놓는다. */
  const revertPhoto = () => {
    setPhotoMsg('');
    pickSeq.current++;
    pickCtrl.current?.abort();
    setPhotoBusy(false);
    dropPending(pendRef.current);
    setPend(member?.photo ? { kind: 'remove' } : null);
  };

  const cancelEdit = () => {
    pickSeq.current++;
    pickCtrl.current?.abort();
    setPhotoBusy(false);
    dropPending(pendRef.current);
    setPend(null);
    setPhotoMsg('');
    setEditing(false);
  };

  if (!member) return null; // RequireAuth 안이라 오지 않는다

  const start = () => {
    setKeptShown(false);
    setNick(member.nickname);
    setBio(member.bio);
    setTried(false);
    setNickServer('');
    setGeneral('');
    setSaved(false);
    setPend(null);
    setPhotoMsg('');
    setEditing(true);
  };

  // 로그아웃이 되면 로그인 상태가 비어 RequireAuth 가 로그인 화면으로 보낸다. 안 되면 로그인 상태를 두고 알린다(머리 단추와 같음).
  const out = async () => {
    if (outBusy) return;
    setOutError('');
    setOutBusy(true);
    try {
      await logout();
    } catch {
      if (mounted.current) setOutError('로그아웃하지 못했습니다. 다시 시도해 주세요');
    } finally {
      if (mounted.current) setOutBusy(false);
    }
  };

  const nickMsg = nickServer || (tried || nick ? checkNick(nick.trim()) : '');
  const bioMsg = checkBio(bio);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (busy || photoBusy) return;
    setTried(true);
    setNickServer('');
    setGeneral('');
    if (checkNick(nick.trim()) || bioMsg) return;
    setBusy(true);
    saving.current = true;
    const gen = currentAuthGen();
    try {
      const photo = pend?.kind === 'new' && pend.id !== undefined ? { photoId: pend.id } : pend?.kind === 'remove' ? { removePhoto: true } : {};
      const m = await updateProfile({ nickname: nick.trim(), bio: bio.trim(), ...photo });
      saving.current = false; // 올려 둔 사진은 이제 내 사진 — 떠나도 버리지 않는다
      setProfile(m, gen);
      if (!mounted.current) return;
      if (pend?.kind === 'new') URL.revokeObjectURL(pend.url);
      setPend(null);
      setEditing(false);
      setSaved(true);
      window.clearTimeout(timer.current);
      timer.current = window.setTimeout(() => setSaved(false), 2200);
    } catch (err) {
      // 저장하지 못해도 적던 내용은 그대로 둔다. 세션이 끝난 401 은 api 가 로그인 화면으로 보낸다.
      saving.current = false;
      // 저장이 실패로 확인됐다 — 이미 화면을 떠났다면 이제 올려 둔 사진을 버린다
      if (!mounted.current) {
        dropPending(pend);
        return;
      }
      const message = (err as Error).message;
      if (err instanceof ApiError && err.status === 409 && message.includes('닉네임'))
        setNickServer('이미 쓰고 있는 닉네임이에요'); // 시안 문구
      else if (err instanceof ApiError && message.includes('닉네임')) setNickServer(message);
      else setGeneral(message);
    } finally {
      if (mounted.current) setBusy(false);
    }
  };

  return (
    <div className="flex flex-col gap-5">
      {saved && (
        <div role="status" className="pop pointer-events-none fixed inset-x-0 bottom-[calc(2.25rem+var(--dock))] z-50 flex justify-center px-4">
          <span className="rounded-[14px] bg-[rgba(25,31,40,0.92)] px-[18px] py-3 text-sm font-semibold text-white shadow-[0_12px_30px_rgba(0,0,0,.25)]">
            저장했어요. 내 글에도 바로 보여요
          </span>
        </div>
      )}
      <Card className={CARD}>
        {!editing ? (
          <div className="flex flex-wrap items-center gap-5">
            <Avatar name={member.nickname} photo={member.photo} className={cn(MY_AVATAR, 'size-[92px] text-4xl shadow-[0_0_0_4px_#fff,0_0_0_6px_#ffd9c2]')} />
            <div className="min-w-0 flex-1 basis-60">
              <h1 className="break-words text-[28px] font-black tracking-tight [overflow-wrap:anywhere]">{member.nickname}</h1>
              <p className={cn('mt-1.5 text-base [overflow-wrap:anywhere]', member.bio ? 'text-ink-sub' : 'text-ink-mute')}>{member.bio || '아직 소개가 없어요'}</p>
              <p className="mt-1 text-[13px] text-ink-mute">@{member.loginId}</p>
            </div>
            <div className="flex gap-2">
              <Button variant="outline" className="h-[46px] rounded-[14px] border-[1.5px] px-[18px]" onClick={start}>
                내 정보 고치기
              </Button>
              <Button type="button" variant="ghost" className="h-[46px] rounded-[14px] bg-ink/5 px-4 hover:bg-ink/10" disabled={outBusy} onClick={out}>
                로그아웃
              </Button>
            </div>
            {outError && (
              <p role="alert" className="basis-full text-sm font-semibold text-danger">
                {outError}
              </p>
            )}
            {/* 휴대폰은 아래 메뉴에 관리자가 없다 — 여기서 들어간다 (#1189). 560px 부터는 옆 메뉴에 있다. */}
            {member.admin && <AdminEntry />}
          </div>
        ) : (
          <form onSubmit={submit} noValidate className="flex flex-wrap gap-7">
            {kept && keptShown && (
              <p role="status" className="basis-full text-sm font-semibold text-amber-800">
                로그인이 끝나기 전에 고치던 내용을 되살렸습니다{kept.photoLost ? ' · 사진은 다시 골라 주세요' : ''}
              </p>
            )}
            <div className="flex flex-col items-center gap-3">
              <Avatar
                name={nick.trim() || member.nickname}
                photo={pend?.kind === 'new' ? pend.url : pend?.kind === 'remove' ? null : member.photo}
                className={cn(MY_AVATAR, 'size-[104px] text-[40px]', photoBusy && 'opacity-60')}
              />
              <input ref={fileInput} type="file" accept={PHOTO_ACCEPT} hidden onChange={pickPhoto} />
              <Button type="button" variant="outline" className="h-11 rounded-xl border-[1.5px] px-3.5 text-sm" disabled={busy} onClick={() => fileInput.current?.click()}>
                {photoBusy && <Loader2 size={16} className="animate-spin" aria-hidden="true" />}
                {pend?.kind === 'new' || (member.photo && pend?.kind !== 'remove') ? '사진 바꾸기' : '사진 올리기'}
              </Button>
              {(pend?.kind === 'new' || (member.photo && pend?.kind !== 'remove')) && (
                <Button type="button" variant="ghost" className="h-11 rounded-xl px-3.5 text-sm" disabled={busy} onClick={revertPhoto}>
                  기본으로 되돌리기
                </Button>
              )}
              {photoMsg && (
                <span role="alert" className="max-w-[160px] text-center text-[13px] font-semibold text-[#b4232f]">
                  {photoMsg}
                </span>
              )}
            </div>
            <div className="flex min-w-0 flex-1 basis-72 flex-col gap-3.5">
              <Field
                id="me-nick"
                label="닉네임"
                autoComplete="nickname"
                value={nick}
                error={nickMsg}
                hint="2~12자 · 한글 · 영문 · 숫자 · _"
                onChange={(e) => {
                  setNick(e.target.value);
                  setNickServer('');
                }}
              />
              <div className="flex flex-col gap-1.5">
                <div className="flex justify-between text-sm">
                  <label htmlFor="me-bio" className="font-bold">
                    소개 한 줄
                  </label>
                  <span className={cn(countChars(bio.trim()) > BIO_MAX ? 'font-bold text-danger' : 'text-ink-mute')}>
                    {countChars(bio.trim())} / {BIO_MAX}
                  </span>
                </div>
                <input
                  id="me-bio"
                  value={bio}
                  aria-invalid={bioMsg ? true : undefined}
                  aria-describedby="me-bio-msg"
                  placeholder="나를 한 줄로 소개해 보세요"
                  onChange={(e) => setBio(e.target.value)}
                  className={cn(
                    'h-[52px] w-full rounded-2xl border-[1.5px] border-line bg-white px-4 text-base placeholder:text-ink-mute focus-visible:border-accent',
                    bioMsg && 'border-[#f04452]',
                  )}
                />
                <span id="me-bio-msg" aria-live="polite" className="min-h-[18px] text-[13px] text-[#b4232f]">
                  {bioMsg}
                </span>
              </div>
              {general && (
                <div role="alert" className="flex items-center gap-2 rounded-[14px] bg-[#ffeef0] px-3.5 py-3 text-sm font-semibold text-[#b4232f]">
                  <CircleAlert size={18} aria-hidden="true" className="shrink-0" />
                  <span className="min-w-0 break-words">{general}</span>
                </div>
              )}
              <div className="flex justify-end gap-2.5">
                <Button type="button" variant="outline" className="h-12 rounded-[14px] px-5" disabled={busy} onClick={cancelEdit}>
                  취소
                </Button>
                <Button type="submit" className="h-12 rounded-[14px] px-6 font-extrabold" disabled={busy || photoBusy}>
                  {busy && <Loader2 size={18} className="animate-spin" aria-hidden="true" />}
                  저장
                </Button>
              </div>
            </div>
          </form>
        )}
      </Card>
      <MyActivity />
    </div>
  );
}
