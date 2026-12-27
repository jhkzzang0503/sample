// 접근성 검사 (#1253) — 홈 · 글 보기 · 글쓰기 · 로그인 화면에 axe 를 돌린다. 실행은 `npm run e2e` (run.mjs 가 서버를 띄운다).
// 걸린 것은 고치지 않고 목록으로 보여 줄 뿐 시험을 실패시키지 않는다(목록은 사람이 보고 이슈로 정한다). 검사가 돌지 못하면(브라우저 · 화면 오류) 실패한다.
// 이 파일만 돌리려면 `E2E_ONLY=접근성 npm run e2e` (Windows PowerShell 은 `$env:E2E_ONLY='접근성'; npm run e2e`).
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import AxeBuilder from '@axe-core/playwright';
import { expect } from './expect.mjs';

const base = process.env.E2E_BASE_URL;
if (!base) throw new Error('E2E_BASE_URL 이 없다 — `npm run e2e` 로 실행한다');

const rid = () => Math.random().toString(36).slice(2, 8);
// 임시 DB 안에서만 쓰는 시험용 계정
const user = { loginId: `ax_${rid()}`, nick: `접근${rid()}`.slice(0, 12), pw: `Pw${rid()}${rid()}9` };

let browser;
after(async () => {
  await browser?.close();
});

/** 화면이 아니라 API 로 가입 · 로그인 · 글 하나 — 쿠키와 XSRF 는 브라우저 문맥이 들고 간다 */
async function prepare(ctx) {
  const api = ctx.request;
  await api.get(`${base}/api/auth/me`); // XSRF 쿠키를 받는다
  const send = async (url, data) => {
    const jar = (await ctx.cookies()).find((c) => c.name === 'XSRF-TOKEN');
    const r = await api.post(`${base}${url}`, { data, headers: { 'X-XSRF-TOKEN': jar ? decodeURIComponent(jar.value) : '' } });
    assert.ok(r.ok(), `${url} → ${r.status()} ${await r.text()}`);
    return r.json().catch(() => null);
  };
  await send('/api/auth/signup', { loginId: user.loginId, nickname: user.nick, password: user.pw });
  await send('/api/auth/login', { loginId: user.loginId, password: user.pw });
  const boards = await (await api.get(`${base}/api/boards`)).json();
  const board = boards.find((b) => b.writable);
  assert.ok(board, '글을 쓸 수 있는 게시판이 없다');
  const title = `접근성 시험 글 ${rid()}`;
  const post = await send('/api/posts', { title, content: `접근성 시험 본문 ${rid()}`, boardId: board.id });
  return { path: `/posts/${post.id}`, title };
}

/** ready — 그 화면이 맞게 떴을 때만 있는 요소(하나 또는 여러 개 · 홈은 제목만으로는 자료를 못 받아도 보이니 만든 글의 제목도)(주소만으로는 로그인으로 튕기거나 「글이 없습니다」가 떠도 모른다) */
async function scan(ctx, t, name, path, ready) {
  const page = await ctx.newPage();
  page.setDefaultNavigationTimeout(90_000);
  await page.goto(`${base}${path}`);
  // 로그인으로 튕겨 다른 화면을 검사하는 일이 없게 — 주소가 그대로여야 한다
  assert.equal(new URL(page.url()).pathname, path, `${name} 화면이 열리지 않고 ${page.url()} 로 옮겨졌다`);
  for (const el of [ready(page)].flat()) await expect(el).toBeVisible();
  await page.waitForLoadState('networkidle');
  assert.equal(new URL(page.url()).pathname, path, `${name} 화면이 검사 도중 ${page.url()} 로 옮겨졌다`);
  for (const el of [ready(page)].flat()) await expect(el).toBeVisible();
  const { violations } = await new AxeBuilder({ page }).analyze();
  t.diagnostic(`[axe] ${name} ${path} — 걸린 것 ${violations.length}건`);
  for (const v of violations) {
    t.diagnostic(`[axe]   ${v.impact ?? '-'} · ${v.id} · ${v.help} · 해당 ${v.nodes.length}곳 (예: ${v.nodes[0].target.join(' ')})`);
  }
  await page.close();
}

test('접근성(axe) — 홈 · 글 보기 · 글쓰기 · 로그인', async (t) => {
  browser = await chromium.launch({ executablePath: process.env.E2E_BROWSER_PATH, headless: true });
  // 로그인 화면은 로그인하지 않은 상태에서 본다 — 로그인한 문맥은 따로 만든다
  const anon = await browser.newContext({ viewport: { width: 1280, height: 900 }, locale: 'ko-KR' });
  const authed = await browser.newContext({ viewport: { width: 1280, height: 900 }, locale: 'ko-KR' });
  try {
    await scan(anon, t, '로그인', '/login', (pg) => pg.getByRole('button', { name: '로그인', exact: true }));
    const post = await prepare(authed);
    await scan(authed, t, '홈', '/', (pg) => [pg.getByRole('heading', { name: '지금 뜨는 글' }), pg.getByText(post.title)]);
    await scan(authed, t, '글 보기', post.path, (pg) => pg.getByRole('heading', { name: post.title }));
    await scan(authed, t, '글쓰기', '/write', (pg) => pg.getByLabel('제목'));
  } finally {
    await anon.close();
    await authed.close();
  }
});
