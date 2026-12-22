import { FormEvent, useEffect, useRef, useState } from 'react';
import { Navigate, useLocation, useNavigate } from 'react-router-dom';
import { Eye, EyeOff, Loader2, CircleAlert } from 'lucide-react';
import { ApiError } from '@/api';
import { safeNext, useAuth } from '@/lib/auth';
import { AuthShell, AuthSwitch } from '@/components/AuthShell';
import { Field } from '@/components/Field';
import { Button } from '@/components/ui/button';

export default function LoginPage() {
  const { member, ready, sessionEnded, login } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const from = (location.state as { from?: unknown } | null)?.from;
  const next = safeNext(from);
  const [form, setForm] = useState({ loginId: '', password: '' });
  const [show, setShow] = useState(false);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  // 이미 로그인해 있으면(또는 방금 로그인했으면) 원래 가려던 곳으로
  if (ready && member) return <Navigate to={next} replace />;

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (busy) return;
    setError('');
    if (!form.loginId.trim()) return setError('아이디를 입력하세요');
    if (!form.password) return setError('비밀번호를 입력하세요');
    setBusy(true);
    try {
      await login(form.loginId.trim(), form.password);
      if (mounted.current) navigate(next, { replace: true });
    } catch (err) {
      if (!mounted.current) return;
      // 틀린 비밀번호(401) · 시도 횟수 초과(429)는 서버 문구를 그대로 보인다
      setError(err instanceof ApiError || err instanceof Error ? err.message : '로그인하지 못했습니다');
      setBusy(false);
    }
  };

  return (
    <AuthShell>
      <div>
        <h1 className="text-[28px] font-black tracking-tight">다시 오셨네요</h1>
        <p className="mt-2 text-[15px] text-ink-sub">가입한 아이디로 로그인해 주세요</p>
      </div>
      {sessionEnded && (
        <p role="status" className="rounded-[14px] bg-amber-50 px-3.5 py-3 text-sm font-semibold text-amber-800">
          로그인이 끝나 다시 로그인해 주세요
        </p>
      )}
      <form onSubmit={submit} className="flex flex-col gap-[18px]" noValidate>
        <Field
          id="lg-id"
          label="아이디"
          placeholder="예: harin_kim"
          autoComplete="username"
          autoCapitalize="none"
          maxLength={20}
          value={form.loginId}
          onChange={(e) => setForm({ ...form, loginId: e.target.value })}
        />
        <Field
          id="lg-pw"
          label="비밀번호"
          type={show ? 'text' : 'password'}
          autoComplete="current-password"
          maxLength={200}
          value={form.password}
          onChange={(e) => setForm({ ...form, password: e.target.value })}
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
        {error && (
          <div role="alert" className="flex items-center gap-2 rounded-[14px] bg-[#ffeef0] px-3.5 py-3 text-sm font-semibold text-[#b4232f]">
            <CircleAlert size={18} aria-hidden="true" className="shrink-0" />
            <span className="min-w-0 break-words">{error}</span>
          </div>
        )}
        <Button type="submit" disabled={busy} className="h-[54px] rounded-2xl text-base font-extrabold">
          {busy && <Loader2 size={20} className="animate-spin" aria-hidden="true" />}
          로그인
        </Button>
      </form>
      <AuthSwitch lead="처음 오셨나요?" to="/signup" label="회원가입" state={{ from }} />
    </AuthShell>
  );
}
