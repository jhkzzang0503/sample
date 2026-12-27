/** 로그인 화면의 비밀번호 세기 — 시안의 막대 넷과 문구. 적은 글자로 보여 주기만 하고 로그인 가부와는 관계없다 (#1159). */
const COLORS = ['var(--meter-track)', '#f04452', '#f5b800', '#3182f6', '#00a372'];
const TEXTS = ['', '너무 짧아요 — 8자 이상', '괜찮아요 — 숫자를 섞으면 더 좋아요', '좋아요', '아주 튼튼해요'];
const FGS = ['var(--meter-fg-0)', 'var(--meter-fg-1)', 'var(--meter-fg-2)', 'var(--meter-fg-3)', 'var(--meter-fg-4)'];

export const strength = (pw: string): number => {
  const len = Array.from(pw).length;
  if (len === 0) return 0;
  if (len < 8) return 1;
  if (/[0-9]/.test(pw) && /[^A-Za-z0-9]/.test(pw)) return 4;
  return /[0-9]/.test(pw) ? 3 : 2;
};

export function PasswordMeter({ password }: { password: string }) {
  const score = strength(password);
  return (
    <div>
      <div aria-hidden="true" className="grid grid-cols-4 gap-1">
        {[1, 2, 3, 4].map((i) => (
          <span key={i} className="h-1 rounded-sm transition-colors duration-300" style={{ background: score >= i ? COLORS[score] : COLORS[0] }} />
        ))}
      </div>
      {/* 막대는 눈으로만 보이니 같은 뜻을 글로도 — 화면 읽기 도구가 바뀔 때 읽는다 */}
      <span aria-live="polite" className="mt-1.5 block min-h-4 text-xs" style={{ color: FGS[score] }}>
        {TEXTS[score]}
      </span>
    </div>
  );
}
