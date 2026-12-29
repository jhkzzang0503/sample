// 접근성 검사 (#1253) — 홈 · 글 보기 · 글쓰기 · 로그인 화면에 axe 를 돌린다. 실행은 `npm run e2e` (run.mjs 가 서버를 띄운다).
// 걸린 것은 고치지 않고 목록으로 보여 줄 뿐 시험을 실패시키지 않는다(목록은 사람이 보고 이슈로 정한다). 검사가 돌지 못하면(브라우저 · 화면 오류) 실패한다.
// 예외: 글자 대비는 밝은 · 어두운 테마 모두 걸리면 실패다 (#1129). 화면을 연 채 테마만 바꿔 잰다. 반응 단추를 누른 상태도 두 테마에서 잰다.
// axe 가 판단하지 못한 곳(incomplete)은 수만 알리고 실패시키지 않는다.
// 나머지 화면(가입 · 게시판 · 내 정보 · 알림 · 검색 · 없는 주소)과 관리자 화면의 네 칸(#1492)까지 보려면 환경변수 `E2E_A11Y_ALL=1` — 시간이 더 걸려 늘 돌리지는 않는다.
// 이 파일만 돌리려면 `E2E_ONLY=접근성 npm run e2e` (Windows PowerShell 은 `$env:E2E_ONLY='접근성'; npm run e2e`).
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import AxeBuilder from '@axe-core/playwright';
import { expect } from './expect.mjs';
import { adminUser, apiSession, login, mkUser, writePost } from './ui.mjs';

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

let darkMs = 0; // 어두운 테마를 재는 데 더 든 시간
const failures = [];
function addContrast(where, violations) {
  for (const v of violations.filter((x) => x.id === 'color-contrast')) for (const n of v.nodes) failures.push(`${where}: ${n.target.join(' ')} (${n.any[0]?.data?.contrastRatio})`);
}
function noteIncomplete(t, where, incomplete) {
  const each = incomplete.map((x) => `${x.id} ${x.nodes.length}곳`);
  if (each.length) t.diagnostic(`[axe] ${where} — 판단하지 못한 것: ${each.join(' · ')}`);
}
/** 열려 있는 화면을 어두운 테마로 바꿔 글자 대비만 잰다 — 고른 값이 없으면 기기 설정을 따른다 */
async function scanDark(t, page, name) {
  const t0 = Date.now();
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  await page.waitForFunction(() => document.documentElement.dataset.theme === 'dark' && !document.documentElement.classList.contains('theme-switching'));
  const { violations, incomplete } = await new AxeBuilder({ page }).withRules(['color-contrast']).analyze();
  addContrast(`${name}(어두운)`, violations);
  noteIncomplete(t, `${name}(어두운)`, incomplete);
  darkMs += Date.now() - t0;
}

/** 열려 있는 화면을 밝은 테마로 되돌려 글자 대비만 잰다 */
async function scanLight(t, page, name) {
  await page.emulateMedia({ colorScheme: 'light', reducedMotion: 'reduce' });
  await page.waitForFunction(() => document.documentElement.dataset.theme === 'light' && !document.documentElement.classList.contains('theme-switching'));
  const { violations, incomplete } = await new AxeBuilder({ page }).withRules(['color-contrast']).analyze();
  addContrast(`${name}(밝은)`, violations);
  noteIncomplete(t, `${name}(밝은)`, incomplete);
}

/** ready — 그 화면이 맞게 떴을 때만 있는 요소(하나 또는 여러 개 · 홈은 제목만으로는 자료를 못 받아도 보이니 만든 글의 제목도)(주소만으로는 로그인으로 튕기거나 「글이 없습니다」가 떠도 모른다) */
async function scan(ctx, t, name, path, ready, open) {
  const page = await ctx.newPage();
  page.setDefaultNavigationTimeout(90_000);
  await page.goto(`${base}${path}`);
  // 로그인으로 튕겨 다른 화면을 검사하는 일이 없게 — 주소가 그대로여야 한다
  assert.equal(new URL(page.url()).pathname, path, `${name} 화면이 열리지 않고 ${page.url()} 로 옮겨졌다`);
  if (open) await open(page); // 주소가 같은 화면 안의 칸(관리자 화면)을 고른다
  for (const el of [ready(page)].flat()) await expect(el).toBeVisible();
  await page.waitForLoadState('networkidle');
  assert.equal(new URL(page.url()).pathname, path, `${name} 화면이 검사 도중 ${page.url()} 로 옮겨졌다`);
  for (const el of [ready(page)].flat()) await expect(el).toBeVisible();
  const { violations, incomplete } = await new AxeBuilder({ page }).analyze();
  t.diagnostic(`[axe] ${name} ${path} — 걸린 것 ${violations.length}건`);
  addContrast(`${name}(밝은)`, violations);
  noteIncomplete(t, `${name}(밝은)`, incomplete);
  for (const v of violations) {
    t.diagnostic(`[axe]   ${v.impact ?? '-'} · ${v.id} · ${v.help} · 해당 ${v.nodes.length}곳 (예: ${v.nodes[0].target.join(' ')})`);
  }
  await scanDark(t, page, name);
  await page.close();
}

/** 글 보기에서 반응을 누른 상태 — 눌린 글자색은 누르기 전 검사에 잡히지 않는다 */
async function scanPressed(ctx, t, post) {
  const page = await ctx.newPage();
  page.setDefaultNavigationTimeout(90_000);
  await page.goto(`${base}${post.path}`);
  await expect(page.getByRole('heading', { name: post.title })).toBeVisible();
  const t0 = Date.now();
  for (const label of ['공감', '도움돼요', '재밌어요']) {
    const button = page.getByRole('button', { name: new RegExp(`^${label} `) }).first();
    await button.click();
    await expect(button).toHaveAttribute('aria-pressed', 'true');
    await page.waitForLoadState('networkidle');
    await scanLight(t, page, `글 보기 · 누른 ${label}`);
    await scanDark(t, page, `글 보기 · 누른 ${label}`);
  }
  t.diagnostic(`[axe] 누른 반응 단추에 든 시간 ${Date.now() - t0}ms`);
  await page.close();
}

test('접근성(axe) — 홈 · 글 보기 · 글쓰기 · 로그인 (밝은 · 어두운 테마)', async (t) => {
  browser = await chromium.launch({ executablePath: process.env.E2E_BROWSER_PATH, headless: true });
  // 로그인 화면은 로그인하지 않은 상태에서 본다 — 로그인한 문맥은 따로 만든다
  const anon = await browser.newContext({ reducedMotion: 'reduce', viewport: { width: 1280, height: 900 }, locale: 'ko-KR' });
  const authed = await browser.newContext({ reducedMotion: 'reduce', viewport: { width: 1280, height: 900 }, locale: 'ko-KR' });
  try {
    await scan(anon, t, '로그인', '/login', (pg) => pg.getByRole('button', { name: '로그인', exact: true }));
    const post = await prepare(authed);
    await scan(authed, t, '홈', '/', (pg) => [pg.getByRole('heading', { name: '지금 뜨는 글' }), pg.getByText(post.title)]);
    await scan(authed, t, '글 보기', post.path, (pg) => pg.getByRole('heading', { name: post.title }));
    await scan(authed, t, '글쓰기', '/write', (pg) => pg.getByLabel('제목'));
    await scanPressed(authed, t, post);
    if (process.env.E2E_A11Y_ALL === '1') {
      const t0 = Date.now();
      await scan(anon, t, '가입', '/signup', (pg) => pg.getByRole('button', { name: '가입하기' }));
      await scan(authed, t, '게시판', '/boards', (pg) => pg.getByText(post.title));
      await scan(authed, t, '내 정보', '/profile', (pg) => pg.getByText(post.title));
      await scan(authed, t, '알림', '/alerts', (pg) => pg.getByRole('heading', { name: '알림', exact: true }));
      await scan(authed, t, '검색', '/search', (pg) => pg.getByRole('heading', { name: '검색' }));
      await scan(authed, t, '없는 주소', '/no-such-page', (pg) => pg.getByText('페이지가 없습니다'));
      t.diagnostic(`[axe] 나머지 화면에 든 시간 ${Date.now() - t0}ms`);
    }
    t.diagnostic(`[axe] 어두운 테마 대비에 더 든 시간 ${darkMs}ms`);
    assert.deepEqual(failures, [], '글자 대비가 모자란다');
  } finally {
    await anon.close();
    await authed.close();
  }
});

/** 관리자 화면의 칸이 비지 않게 — 신고 셋(기다림 · 숨김 · 문제없음) · 정지한 회원 하나. 처리 기록은 그 처리로 생긴다 */
async function prepareAdmin() {
  const [author, reporter, stopped] = [mkUser(), mkUser(), mkUser()];
  const sessions = [];
  const as = async (u, opts) => {
    const s = await apiSession(base, u, opts);
    sessions.push(s);
    return s;
  };
  try {
    const writer = await as(author);
    const reporting = await as(reporter);
    await as(stopped);
    const titles = ['기다림', '숨김', '문제없음'].map((k) => `관리 ${k} ${rid()}`);
    for (const title of titles) {
      const post = await writePost(writer, title);
      await reporting.send('POST', `/api/posts/${post.id}/report`, { reason: 'AD', detail: '접근성 시험 신고' });
    }
    const admin = await as(adminUser(), { join: false });
    const reports = (await admin.send('GET', '/api/admin/reports?size=50')).content;
    for (const [title, status] of [[titles[1], 'HIDE'], [titles[2], 'PASS']]) {
      await admin.send('PUT', `/api/admin/reports/${reports.find((r) => r.title === title).id}/status`, { status });
    }
    const member = (await admin.send('GET', `/api/admin/members?q=${encodeURIComponent(stopped.nick)}`)).content[0];
    await admin.send('PUT', `/api/admin/members/${member.id}/suspended`, { suspended: true });
    return { titles, nick: stopped.nick };
  } finally {
    for (const s of sessions) await s.dispose();
  }
}

test('접근성(axe) — 관리자 화면 (E2E_A11Y_ALL · 밝은 · 어두운 테마)', { skip: process.env.E2E_A11Y_ALL !== '1' }, async (t) => {
  const t0 = Date.now();
  const from = failures.length;
  browser ??= await chromium.launch({ executablePath: process.env.E2E_BROWSER_PATH, headless: true });
  const data = await prepareAdmin();
  const ctx = await browser.newContext({ reducedMotion: 'reduce', viewport: { width: 1280, height: 900 }, locale: 'ko-KR' });
  try {
    const page = await ctx.newPage();
    await page.goto(`${base}/login`);
    await login(page, adminUser());
    await page.waitForURL(`${base}/`);
    await page.close();
    const tab = (name) => (pg) => pg.getByRole('button', { name, exact: true }).click();
    await scan(ctx, t, '관리자 · 신고', '/admin', (pg) => data.titles.map((title) => pg.getByText(title).first()));
    await scan(ctx, t, '관리자 · 회원', '/admin', (pg) => [pg.getByRole('row', { name: new RegExp(data.nick) }), pg.getByText('정지', { exact: true })], tab('회원'));
    await scan(ctx, t, '관리자 · 게시판', '/admin', (pg) => [pg.getByRole('heading', { name: '게시판', exact: true }), pg.getByRole('row').nth(1)], tab('게시판'));
    await scan(ctx, t, '관리자 · 처리 기록', '/admin', (pg) => pg.getByText(`${data.nick} 회원`), tab('처리 기록'));
    t.diagnostic(`[axe] 관리자 화면에 든 시간 ${Date.now() - t0}ms`);
    assert.deepEqual(failures.slice(from), [], '관리자 화면의 글자 대비가 모자란다');
  } finally {
    await ctx.close();
  }
});
