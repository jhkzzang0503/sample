// 띄워 보기(app.mjs · #1293)의 시험 자료 — 임시 DB 에만 넣는다. 그림에 나오는 것은 이것뿐이다.
// 비밀번호는 실행마다 새로 만들어 그 실행의 임시 폴더 파일에만 적는다(화면 · 기록에 찍지 않는다).
import crypto from 'node:crypto';
import { request } from 'playwright-core';

const password = () => `Pw${crypto.randomBytes(9).toString('base64url')}9`;

export function makeAccounts({ admin }) {
  const list = {
    user: { loginId: 'test_user', nickname: '시험회원', password: password() },
    friend: { loginId: 'test_friend', nickname: '시험친구', password: password() },
  };
  if (admin) list.admin = { loginId: 'test_admin', nickname: '시험관리', password: password() };
  return list;
}

/** 계정 하나의 API 창구 — 쿠키와 XSRF 는 요청 문맥이 들고 간다 */
async function session(baseURL, account, { signup }) {
  const api = await request.newContext({ baseURL, timeout: 60_000 });
  const send = async (method, url, data) => {
    const jar = (await api.storageState()).cookies.find((c) => c.name === 'XSRF-TOKEN');
    const r = await api.fetch(url, { method, data, headers: { 'X-XSRF-TOKEN': jar ? decodeURIComponent(jar.value) : '' } });
    if (!r.ok()) throw new Error(`${method} ${url} → ${r.status()}`);
    return r.json().catch(() => null);
  };
  await api.get('/api/auth/me'); // XSRF 쿠키를 받는다
  if (signup) await send('POST', '/api/auth/signup', account);
  await send('POST', '/api/auth/login', { loginId: account.loginId, password: account.password });
  await api.get('/api/auth/me'); // 로그인 뒤의 XSRF 쿠키
  return { api, send };
}

/** 있으면 좋은 자료 — 옛 판에 없는 기능이어도 나머지는 넣는다 */
async function optional(warn, what, fn) {
  try {
    return await fn();
  } catch (e) {
    warn(`시험 자료 「${what}」를 넣지 못함: ${e.message}`);
    return null;
  }
}

/** 계정 · 게시판별 글 · 댓글 · 공감 · 저장 · 신고를 넣고, 그림이 열 글 번호를 돌려준다 */
export async function seed(baseURL, accounts, warn) {
  const opened = [];
  try {
    const open = async (a) => {
      const s = await session(baseURL, a, { signup: true });
      opened.push(s.api);
      return s;
    };
    const user = await open(accounts.user);
    const friend = await open(accounts.friend);
    if (accounts.admin) await open(accounts.admin); // 관리자 목록에 넣기 전에 가입해 둔다

    const boards = (await optional(warn, '게시판 목록', () => user.send('GET', '/api/boards'))) ?? [];
    const writable = boards.filter((b) => b.writable);
    let post = null;
    for (const [i, board] of (writable.length ? writable : [{ id: undefined, name: '' }]).entries()) {
      const p = await user.send('POST', '/api/posts', {
        boardId: board.id,
        title: `시험 글 ${i + 1} — ${board.name || '게시판'}`,
        content: '띄워 보기용 시험 글입니다.\n줄을 바꾼 둘째 줄과, 휴대폰 폭에서 줄이 넘어가는지 보기 위한 조금 긴 문장이 이어집니다.',
      });
      post ??= p;
    }
    await optional(warn, '댓글 · 답글', async () => {
      const c = await friend.send('POST', `/api/posts/${post.id}/comments`, { content: '시험 댓글입니다.' });
      await user.send('POST', `/api/posts/${post.id}/comments`, { content: '시험 답글입니다.', parentId: c.id });
    });
    await optional(warn, '공감', () => friend.send('PUT', `/api/posts/${post.id}/reaction`, { kind: 'LIKE' }));
    await optional(warn, '저장', () => user.send('PUT', `/api/posts/${post.id}/save`));
    await optional(warn, '신고', () => friend.send('POST', `/api/posts/${post.id}/report`, { reason: 'AD', detail: '시험 신고입니다.' }));
    return { postId: post.id };
  } finally {
    for (const api of opened) await api.dispose();
  }
}

/** 관리자만 쓰는 게시판(공지)에 글 하나 — 관리자 목록을 넣고 다시 띄운 뒤에 부른다 */
export async function seedNotice(baseURL, accounts, warn) {
  await optional(warn, '공지', async () => {
    const s = await session(baseURL, accounts.admin, { signup: false });
    try {
      const boards = await s.send('GET', '/api/boards');
      const notice = boards.find((b) => b.adminOnly && b.writable);
      if (notice) await s.send('POST', '/api/posts', { boardId: notice.id, title: '시험 공지', content: '띄워 보기용 시험 공지입니다.' });
    } finally {
      await s.api.dispose();
    }
  });
}
