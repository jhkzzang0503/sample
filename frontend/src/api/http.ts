export const PAGE_SIZE = 10;

const OFFLINE = '서버에 연결할 수 없습니다';

/** 서버가 오류로 답한 경우 — 화면이 404(없는 글)와 그 밖을 나눠 보여 준다 (#1070). */
export class ApiError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
  }
}

// 로그인 · 로그아웃마다 올라가는 번호 (#1071). 요청을 보낸 때의 번호가 지금과 다르면 그 결과(늦게 온 /me 응답 · 401)는
// 새 로그인 상태를 덮지 않는다.
let authGen = 0;
export const currentAuthGen = () => authGen;
export const bumpAuthGen = () => ++authGen;

// 세션이 끝나 401 이 오면 로그인 화면으로 보내도록 알린다 (#1071) — 받는 쪽은 AuthProvider. gen 은 요청을 보낸 때의 번호.
let onUnauthorized: (gen: number) => void = () => {};
// 사람이 한 요청이 성공했다 (#1120) — 알림 확인이 401 로 멈춰 있었다면 다시 돌게 한다. 받는 쪽은 AlertsProvider.
let onHumanOk: () => void = () => {};
export const setHumanOkHandler = (fn: () => void) => {
  onHumanOk = fn;
};
export const setUnauthorizedHandler = (fn: (gen: number) => void) => {
  onUnauthorized = fn;
};

// 정지된 회원의 401 (#1503) — 서버(SecurityConfig.SuspendedFilter.MESSAGE)의 글과 같아야 한다. 서버는 첫 요청에서 세션을 끝내므로
// 스스로 보낸 확인이 이 답을 먼저 받을 수 있다 — 그래서 background 도 알린다(화면은 옮기지 않는다).
const SUSPENDED_MESSAGE = '이용이 정지된 계정입니다';
// 뒤에 보낸 요청이 성공하면 끈다(다른 탭에서 로그인한 것) — 정지를 알기 전에 보낸 요청의 늦은 성공은 suspendedSeen 으로 거른다.
let suspendedSeen = 0;
let onSuspended: (gen: number, suspended: boolean) => void = () => {};
export const setSuspendedHandler = (fn: (gen: number, suspended: boolean) => void) => {
  onSuspended = fn;
};

/** 서버가 내려 준 XSRF-TOKEN 쿠키 값 — 쓰기 요청의 X-XSRF-TOKEN 머리글로 되돌려 보낸다 (요청 위조 방어). */
function xsrfToken(): string | null {
  const m = document.cookie.match(/(?:^|;\s*)XSRF-TOKEN=([^;]*)/);
  return m ? decodeURIComponent(m[1]) : null;
}

/**
 * 요청마다 기다리는 시간 (#1243) — 서버가 응답하지 않아도 화면이 끝없이 기다리지 않게 한다.
 * 사진 올리기는 느린 망을 생각해 300초(5MB 를 초당 약 17KB 로도 올린다). 한계: 「멈춘 시간」이 아니라 「전체 시간」을 재므로 그보다 느린 망에서는 정상 진행 중이어도 끊긴다.
 */
export const REQUEST_TIMEOUT_MS = 15_000;
export const UPLOAD_TIMEOUT_MS = 300_000;

/**
 * 정한 시간 안에 응답이 오지 않았다 (#1243). write — 서버에 쓰는 요청(POST · PUT · DELETE)이면 서버가 이미 처리했는지 알 수 없다 —
 * 자동으로 다시 보내지 않고, 화면이 「올라갔을 수 있으니 확인」으로 안내한다.
 */
export class TimeoutError extends Error {
  constructor(readonly write: boolean) {
    super(write ? '서버 응답이 늦어요. 처리됐을 수 있으니 확인한 뒤 다시 해 주세요' : '서버가 응답하지 않아요. 잠시 뒤 다시 해 주세요');
  }
}

/** background — 화면이 스스로 보내는 확인(알림 30초 확인 · #1120). 서버가 로그인 만료를 늘리지 않게 표시하고, 401 이 와도 로그인 화면으로 옮기지 않는다. */
export async function call<T>(path: string, init?: RequestInit, background = false): Promise<T> {
  const gen = authGen;
  const seen = suspendedSeen;
  const method = (init?.method ?? 'GET').toUpperCase();
  const write = method !== 'GET' && method !== 'HEAD';
  // 시간 제한 — 넘으면 요청을 끊는다. 부르는 쪽이 준 signal(검색의 취소)도 함께 따른다.
  const ctrl = new AbortController();
  let timedOut = false;
  const timer = window.setTimeout(
    () => {
      timedOut = true;
      ctrl.abort();
    },
    init?.body instanceof FormData ? UPLOAD_TIMEOUT_MS : REQUEST_TIMEOUT_MS,
  );
  const outer = init?.signal;
  if (outer) {
    if (outer.aborted) ctrl.abort();
    else outer.addEventListener('abort', () => ctrl.abort(), { once: true });
  }
  try {
    // 사진 올리기(FormData)는 브라우저가 경계 문자열이 든 Content-Type 을 직접 붙인다
    const headers: Record<string, string> = init?.body instanceof FormData ? {} : { 'Content-Type': 'application/json' };
    if (background) headers['X-Background'] = 'poll';
    if (write) {
      // 쿠키가 아직 없으면(처음 열자마자 · 쿠키를 지운 뒤) 한 번 받아 온다 — 응답 코드는 보지 않는다
      if (!xsrfToken()) await fetch('/api/auth/me', { signal: ctrl.signal }).catch(() => undefined);
      const t = xsrfToken();
      if (t) headers['X-XSRF-TOKEN'] = t;
    }
    // 응답을 못 받으면 브라우저 원문 오류 대신 안내한다 (#554)
    const res = await fetch(path, { ...init, headers, signal: ctrl.signal }).catch(() => {
      throw new Error(OFFLINE);
    });
    if (!res.ok) {
      // 서버 안내 문구가 있으면 보여 준다 (#133 · 예: 「제목은 100자 이하로 입력하세요」)
      const body = await res.json().catch(() => null);
      // JSON 이 아닌 5xx 는 서버 앞단(프록시 등)이 서버에 못 닿은 응답으로 본다 (#554)
      if (res.status >= 500 && body === null) throw new Error(OFFLINE);
      // 로그인 중에 온 401 은 세션이 끝난 것 — 로그인 시도 자체의 401(틀린 비밀번호)은 화면이 문구로 보인다
      if (res.status === 401 && path !== '/api/auth/login') {
        if (body?.message === SUSPENDED_MESSAGE) {
          suspendedSeen++;
          onSuspended(gen, true);
        }
        if (!background) onUnauthorized(gen);
      }
      throw new ApiError(body?.message ?? `요청 실패 (${res.status})`, res.status);
    }
    const out = res.status === 204 ? (undefined as T) : ((await res.json()) as T);
    // 가입은 로그인 없이도 성공하므로 끄는 근거가 아니다
    if (seen === suspendedSeen && path !== '/api/auth/signup') onSuspended(gen, false);
    if (!background) onHumanOk();
    return out;
  } catch (e) {
    // 시간이 지나서 끊긴 것만 시간 초과로 본다 — 부르는 쪽이 취소한 것은 그대로 던진다
    if (timedOut && !outer?.aborted && !(e instanceof ApiError)) throw new TimeoutError(write);
    throw e;
  } finally {
    window.clearTimeout(timer);
  }
}
