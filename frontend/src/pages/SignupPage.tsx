import { FormEvent, useEffect, useRef, useState } from 'react';
import { Link, Navigate, useLocation } from 'react-router-dom';
import { CheckCircle2, CircleAlert, Loader2 } from 'lucide-react';
import { ApiError, signup } from '@/api';
import { useAuth } from '@/lib/auth';
import { AuthShell, AuthSwitch, SignupIntro } from '@/components/AuthShell';
import { Field } from '@/components/Field';
import { Button } from '@/components/ui/button';

type Key = 'loginId' | 'nickname' | 'password' | 'password2';
type Errors = Partial<Record<Key, string>>;

// 서버(SignupRequest)와 같은 규칙 — 서버가 다시 검증하니 여기는 빨리 알려 주기 위한 것.
const check = (f: Record<Key, string>): Errors => {
  const e: Errors = {};
  if (!f.loginId) e.loginId = '아이디를 입력하세요';
  else if (!/^[a-z0-9_]{4,20}$/.test(f.loginId)) e.loginId = '아이디는 영문 소문자 · 숫자 · _ 로 4~20자여야 합니다';
  if (!f.nickname) e.nickname = '닉네임을 입력하세요';
  else if (!/^[가-힣A-Za-z0-9_]{2,12}$/.test(f.nickname)) e.nickname = '닉네임은 한글 · 영문 · 숫자 · _ 로 2~12자여야 합니다';
  if (!f.password) e.password = '비밀번호를 입력하세요';
  else if (Array.from(f.password).length < 8 || Array.from(f.password).length > 64 || !/[A-Za-z]/.test(f.password) || !/[0-9]/.test(f.password))
    e.password = '비밀번호는 영문과 숫자를 모두 포함해 8~64자여야 합니다';
  else if (new TextEncoder().encode(f.password).length > 72) e.password = '비밀번호가 너무 깁니다 (한글은 한 글자가 3바이트 · 합계 72바이트 이하)';
  else if (f.password === f.loginId) e.password = '비밀번호는 아이디와 달라야 합니다';
  if (!e.password && f.password2 !== f.password) e.password2 = '위의 비밀번호와 같지 않습니다';
  return e;
};

/** 서버가 거부한 이유를 어느 칸 옆에 보일지 — 문구에 든 항목 이름으로 고른다. */
const fieldOf = (message: string): Key | null => {
  if (message.startsWith('비밀번호')) return 'password';
  const id = message.includes('아이디');
  const nick = message.includes('닉네임');
  if (id && nick) return null; // 둘 다 든 문구(동시 가입 충돌 등)는 어느 한 칸에 붙이지 않고 폼 아래 공통 안내로
  if (id) return 'loginId';
  if (nick) return 'nickname';
  return null;
};

export default function SignupPage() {
  const { member, ready } = useAuth();
  const nav = useLocation().state as { from?: unknown; back?: unknown } | null;
  const from = nav?.from;
  const back = nav?.back; // 열려던 글의 「목록」이 돌아갈 곳 — 로그인까지 이어 준다 (#1243)
  const [form, setForm] = useState<Record<Key, string>>({ loginId: '', nickname: '', password: '', password2: '' });
  const [tried, setTried] = useState(false);
  const [server, setServer] = useState<Errors>({});
  const [general, setGeneral] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState<string | null>(null);
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  if (ready && member && !done) return <Navigate to="/" replace />;

  const local = check(form);
  // 형식이 맞는 칸 — 아이디 · 닉네임이 이미 쓰이는지는 가입을 누를 때만 알 수 있어 「형식이 맞아요」까지만 말한다
  // 「한 번 더」는 적은 값이 위의 값과 실제로 같을 때만 (위 칸이 틀려도 local 에는 password2 오류가 안 생긴다)
  const good = (k: Key) => !!form[k] && !local[k] && !server[k] && (k !== 'password2' || form.password2 === form.password);
  const shown = (k: Key) => server[k] ?? (tried || form[k] ? local[k] : undefined);
  const set = (k: Key, v: string) => {
    setForm({ ...form, [k]: v });
    setServer((s) => ({ ...s, [k]: undefined })); // 고치면 서버가 거부했던 안내는 걷는다
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (busy) return;
    setTried(true);
    setGeneral('');
    setServer({});
    if (Object.keys(local).length > 0) return;
    setBusy(true);
    try {
      const m = await signup({ loginId: form.loginId, nickname: form.nickname, password: form.password });
      if (mounted.current) setDone(m.nickname);
    } catch (err) {
      if (!mounted.current) return;
      const message = (err as Error).message;
      const k = err instanceof ApiError ? fieldOf(message) : null;
      if (k) setServer({ [k]: message });
      else setGeneral(message);
      setBusy(false);
    }
  };

  if (done) {
    return (
      <AuthShell intro={<SignupIntro nickname={done} />}>
        <div className="pop flex flex-col items-center gap-3.5 text-center">
          <CheckCircle2 size={72} className="text-accent-text" aria-hidden="true" />
          <h1 className="break-words text-[26px] font-black tracking-tight">{done}님, 환영해요</h1>
          <p className="text-[15px] text-ink-sub">로그인하면 바로 시작할 수 있어요</p>
          <Button asChild className="mt-1 h-[52px] rounded-2xl px-7 text-base font-extrabold">
            <Link to="/login" state={{ from, back }}>
              로그인하러 가기
            </Link>
          </Button>
        </div>
      </AuthShell>
    );
  }

  return (
    <AuthShell intro={<SignupIntro nickname={form.nickname} />}>
      <div>
        <h1 className="text-[28px] font-black tracking-tight">처음 뵙겠습니다</h1>
        <p className="mt-2 text-[15px] text-ink-sub">아이디와 닉네임만 정하면 바로 시작해요</p>
      </div>
      <form onSubmit={submit} className="flex flex-col gap-3.5" noValidate>
        <Field
          id="su-id"
          label="아이디"
          placeholder="영문 소문자와 숫자"
          autoComplete="username"
          autoCapitalize="none"
          maxLength={20}
          value={form.loginId}
          error={shown('loginId')}
          valid={good('loginId')}
          okText="형식이 맞아요"
          hint="4~20자 · 영문 소문자 · 숫자 · _"
          onChange={(e) => set('loginId', e.target.value)}
        />
        <Field
          id="su-nick"
          label="닉네임"
          placeholder="동료들에게 보일 이름"
          autoComplete="nickname"
          maxLength={12}
          value={form.nickname}
          error={shown('nickname')}
          valid={good('nickname')}
          okText="형식이 맞아요"
          hint="2~12자 · 한글 · 영문 · 숫자 · _"
          onChange={(e) => set('nickname', e.target.value)}
        />
        <Field
          id="su-pw"
          label="비밀번호"
          type="password"
          placeholder="8자 이상, 영문과 숫자 함께"
          autoComplete="new-password"
          value={form.password}
          error={shown('password')}
          valid={good('password')}
          okText="형식이 맞아요"
          onChange={(e) => set('password', e.target.value)}
        />
        <Field
          id="su-pw2"
          label="비밀번호 한 번 더"
          type="password"
          placeholder="위와 똑같이 적어 주세요"
          autoComplete="new-password"
          value={form.password2}
          error={shown('password2')}
          valid={good('password2')}
          okText="똑같아요"
          onChange={(e) => set('password2', e.target.value)}
        />
        {general && (
          <div role="alert" className="mb-2 flex items-center gap-2 rounded-[14px] bg-[#ffeef0] px-3.5 py-3 text-sm font-semibold text-[#b4232f]">
            <CircleAlert size={18} aria-hidden="true" className="shrink-0" />
            <span className="min-w-0 break-words">{general}</span>
          </div>
        )}
        <Button type="submit" disabled={busy} className="mt-1 h-[54px] rounded-2xl text-base font-extrabold">
          {busy && <Loader2 size={20} className="animate-spin" aria-hidden="true" />}
          가입하기
        </Button>
      </form>
      <AuthSwitch lead="이미 회원이세요?" to="/login" label="로그인" state={{ from, back }} />
    </AuthShell>
  );
}
