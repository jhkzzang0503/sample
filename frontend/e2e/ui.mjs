// 화면 시험이 함께 쓰는 준비 코드 (#1492 에서 screens.test.mjs 의 것을 옮김) — 시험 계정 · 화면의 가입 · 로그인 · 실패 때 화면 보이기 · API 창구
import assert from 'node:assert/strict';
import { request } from 'playwright-core';
import { expect } from './expect.mjs';

export const rid = () => Math.random().toString(36).slice(2, 8);
// 시험용 계정 — 매번 새로 가입하는 임시 DB 안에서만 쓰는 값
export const mkUser = () => ({ loginId: `e2e_${rid()}`, nick: `이이${rid()}`.slice(0, 12), pw: `Pw${rid()}${rid()}9` });

/** 실패하면 그때 화면의 주소 · 안내 글을 함께 보여 준다 */
export async function dump(page, e) {
  const text = await page.locator('body').innerText().then((s) => s.replace(/\s+/g, ' ').slice(0, 500), () => '(읽지 못함)');
  e.message += `\n  [화면] ${page.url()} — ${text}`;
  throw e;
}

/** 비밀번호 칸 채우기 — 실패하면 오류 글(message · stack · log 의 fill("…"))에 값이 남지 않게 가린다 */
async function fillSecret(field, value) {
  try {
    await field.fill(value);
  } catch (e) {
    for (const k of ['message', 'stack']) if (e[k]) e[k] = e[k].replaceAll(value, '***');
    if (e.log) e.log = e.log.map((l) => l.replaceAll(value, '***'));
    throw e;
  }
}

export async function newWindow(browser, width = 1280, height = 900) {
  const ctx = await browser.newContext({ viewport: { width, height }, locale: 'ko-KR' });
  const page = await ctx.newPage();
  page.setDefaultTimeout(20_000);
  page.setDefaultNavigationTimeout(90_000); // 처음 열 때 개발 서버가 느리다
  page.on('pageerror', (e) => {
    throw e;
  });
  return { ctx, page };
}

export async function signup(base, page, u) {
  await page.goto(`${base}/signup`);
  await page.getByLabel('아이디').fill(u.loginId);
  await page.getByLabel('닉네임').fill(u.nick);
  await fillSecret(page.getByLabel('비밀번호', { exact: true }), u.pw);
  await fillSecret(page.getByLabel('비밀번호 한 번 더'), u.pw);
  await page.getByRole('button', { name: '가입하기' }).click();
  await expect(page.getByRole('heading', { name: /환영해요/ })).toBeVisible();
}

export async function login(page, u) {
  await page.getByLabel('아이디').fill(u.loginId);
  await fillSecret(page.getByLabel('비밀번호', { exact: true }), u.pw);
  await page.getByRole('button', { name: '로그인', exact: true }).click();
}

export async function logout(base, page) {
  await page.goto(`${base}/profile`);
  await page.getByRole('button', { name: '로그아웃' }).filter({ visible: true }).first().click();
  await page.waitForURL(/\/login$/);
}

/** 화면이 아니라 API 로 쓰는 창구 — 쿠키와 XSRF 는 playwright 의 요청 문맥이 들고 간다. join 이면 가입부터 */
export async function apiSession(base, u, { join = true } = {}) {
  const api = await request.newContext({ baseURL: base, timeout: 60_000 });
  const send = async (method, url, data) => {
    const jar = (await api.storageState()).cookies.find((c) => c.name === 'XSRF-TOKEN');
    const r = await api.fetch(url, { method, data, headers: { 'X-XSRF-TOKEN': jar ? decodeURIComponent(jar.value) : '' } });
    assert.ok(r.ok(), `${method} ${url} → ${r.status()} ${await r.text()}`);
    return r.json().catch(() => null);
  };
  await api.get('/api/auth/me'); // XSRF 쿠키를 받는다
  if (join) await send('POST', '/api/auth/signup', { loginId: u.loginId, nickname: u.nick, password: u.pw });
  await send('POST', '/api/auth/login', { loginId: u.loginId, password: u.pw });
  return { send, dispose: () => api.dispose() };
}

/** 글을 쓸 수 있는 첫 게시판에 글 하나 */
export async function writePost(session, title, content = `본문 ${rid()}`) {
  const board = (await session.send('GET', '/api/boards')).find((b) => b.writable);
  assert.ok(board, '글을 쓸 수 있는 게시판이 없다');
  return session.send('POST', '/api/posts', { title, content, boardId: board.id });
}

/** run.mjs 가 만든 시험용 관리자 */
export function adminUser() {
  const { E2E_ADMIN_ID: loginId, E2E_ADMIN_PW: pw } = process.env;
  if (!loginId || !pw) throw new Error('E2E_ADMIN_ID · E2E_ADMIN_PW 가 없다 — `npm run e2e` 로 실행한다');
  return { loginId, pw };
}
