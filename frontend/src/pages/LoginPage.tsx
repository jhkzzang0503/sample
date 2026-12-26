import { FormEvent, useEffect, useRef, useState } from 'react';
import { Navigate, useLocation, useNavigate } from 'react-router-dom';
import { Eye, EyeOff, Loader2, CircleAlert, Lock, User } from 'lucide-react';
import { ApiError } from '@/api';
import { safeBack, safeNext, useAuth } from '@/lib/auth';
import { AuthShell, AuthSwitch, LoginCards, LoginPhoneCards } from '@/components/AuthShell';
import { PasswordMeter } from '@/components/PasswordMeter';
import { Field } from '@/components/Field';
import { Button } from '@/components/ui/button';

export default function LoginPage() {
  const { member, ready, sessionEnded, login } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const from = (location.state as { from?: unknown } | null)?.from;
  const next = safeNext(from);
  // 열려던 글의 「목록」이 돌아갈 곳 — 로그인을 다녀와도 잊지 않게 되돌아갈 때 함께 싣는다 (#1243)
  const back = safeBack((location.state as { back?: unknown } | null)?.back);
  const nextState = back ? { from: back } : undefined;
  const [form, setForm] = useState({ loginId: '', password: '' });
  const [show, setShow] = useState(false);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  // 실패할 때마다 올린다 — 홀짝으로 shake · shake2 를 번갈아 붙여 연달아 틀려도 다시 흔들린다 (#1159)
  const [shakes, setShakes] = useState(0);
  // 틀린 칸의 빨간 테두리 — 빈 칸이면 그 칸 · 서버가 401 로 거부하면 어느 쪽이 틀렸는지 드러내지 않게 두 칸 모두 (server · 연결 실패 · 429 · 서버 오류는 안내 문구와 흔들림만). 다시 적기 시작하면 걷는다.
  const [bad, setBad] = useState({ id: false, pw: false, server: false });
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  // 이미 로그인해 있으면(또는 방금 로그인했으면) 원래 가려던 곳으로
  if (ready && member) return <Navigate to={next} replace state={nextState} />;

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (busy) return;
    const fail = (message: string, mark: { id: boolean; pw: boolean; server: boolean }) => {
      setError(message);
      setBad(mark);
      setShakes((n) => n + 1);
    };
    setError('');
    setBad({ id: false, pw: false, server: false });
    if (!form.loginId.trim()) return fail('아이디를 입력하세요', { id: true, pw: false, server: false });
    if (!form.password) return fail('비밀번호를 입력하세요', { id: false, pw: true, server: false });
    setBusy(true);
    try {
      await login(form.loginId.trim(), form.password);
      if (mounted.current) navigate(next, { replace: true, state: nextState });
    } catch (err) {
      if (!mounted.current) return;
      // 틀린 비밀번호(401) · 시도 횟수 초과(429)는 서버 문구를 그대로 보인다
      fail(err instanceof ApiError || err instanceof Error ? err.message : '로그인하지 못했습니다', err instanceof ApiError && err.status === 401 ? { id: true, pw: true, server: true } : { id: false, pw: false, server: false });
      setBusy(false);
    }
  };

  return (
    <AuthShell cards={<LoginCards />} phoneCards={<LoginPhoneCards />}>
      <div>
        <h1 className="text-[28px] font-black tracking-tight">다시 오셨네요</h1>
        <p className="mt-2 text-[15px] text-ink-sub">가입한 아이디로 로그인해 주세요</p>
      </div>
      {sessionEnded && (
        <p role="status" className="rounded-[14px] bg-amber-50 px-3.5 py-3 text-sm font-semibold text-amber-800">
          로그인이 끝나 다시 로그인해 주세요
        </p>
      )}
      <form onSubmit={submit} className={`flex flex-col gap-[18px] ${shakes === 0 ? '' : shakes % 2 ? 'shake' : 'shake2'}`} noValidate>
        <Field
          id="lg-id"
          label="아이디"
          placeholder="예: harin_kim"
          autoComplete="username"
          autoCapitalize="none"
          maxLength={20}
          leading={<User size={18} />}
          valid={form.loginId.trim().length >= 3}
          invalid={bad.id}
          value={form.loginId}
          onChange={(e) => {
            setForm({ ...form, loginId: e.target.value });
            setBad((b) => (b.server ? { id: false, pw: false, server: false } : { ...b, id: false }));
          }}
        />
        <Field
          id="lg-pw"
          label="비밀번호"
          type={show ? 'text' : 'password'}
          autoComplete="current-password"
          maxLength={200}
          placeholder="8자 이상"
          leading={<Lock size={18} />}
          invalid={bad.pw}
          value={form.password}
          onChange={(e) => {
            setForm({ ...form, password: e.target.value });
            setBad((b) => (b.server ? { id: false, pw: false, server: false } : { ...b, pw: false }));
          }}
          trailing={
            <Button
              type="button"
              variant="ghost"
              size="icon"
              aria-label={show ? '비밀번호 숨기기' : '비밀번호 보기'}
              aria-pressed={show}
              onClick={() => setShow((v) => !v)}
            >
              {show ? <EyeOff size={20} /> : <Eye size={20} />}
            </Button>
          }
        />
        <div className="-mt-3.5">
          <PasswordMeter password={form.password} />
        </div>
        {error && (
          <div role="alert" className="flex items-center gap-2 rounded-[14px] bg-[#ffeef0] px-3.5 py-3 text-sm font-semibold text-[#b4232f]">
            <CircleAlert size={18} aria-hidden="true" className="shrink-0" />
            <span className="min-w-0 break-words">{error}</span>
          </div>
        )}
        <Button type="submit" disabled={busy} className="h-[54px] rounded-2xl text-base font-extrabold">
          {busy && <Loader2 size={20} className="animate-spin" aria-hidden="true" />}
          {busy ? '확인하는 중…' : '로그인'}
        </Button>
      </form>
      <AuthSwitch lead="처음 오셨나요?" to="/signup" label="회원가입" state={{ from, back }} />
    </AuthShell>
  );
}
