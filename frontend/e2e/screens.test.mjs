// 화면 자동 시험 (#1242) — 핵심 길 · 가로 넘침 · 로그인 우회. 실행은 `npm run e2e` (run.mjs 가 서버를 띄운다).
// 요소는 글자 · 역할로 잡는다 — 화면 문구가 바뀌면 여기를 같이 고친다.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { expect } from './expect.mjs';

const base = process.env.E2E_BASE_URL;
if (!base) throw new Error('E2E_BASE_URL 이 없다 — `npm run e2e` 로 실행한다');

const rid = () => Math.random().toString(36).slice(2, 8);
// 시험용 계정 — 매번 새로 가입하는 임시 DB 안에서만 쓰는 값
const mkUser = () => ({ loginId: `e2e_${rid()}`, nick: `이이${rid()}`.slice(0, 12), pw: `Pw${rid()}${rid()}9` });
const A = mkUser();
const B = mkUser();
const title = `자동시험 글 ${rid()}`;
const body = `자동시험 본문 ${rid()}`;
const comment = `자동시험 댓글 ${rid()}`;
const reply = `자동시험 답글 ${rid()}`;
let postPath = '';

let browser;
before(async () => {
  browser = await chromium.launch({ executablePath: process.env.E2E_BROWSER_PATH, headless: true });
});
after(async () => {
  await browser?.close();
});

/** 실패하면 그때 화면의 주소 · 안내 글을 함께 보여 준다 */
async function dump(page, e) {
  const text = await page.locator('body').innerText().then((s) => s.replace(/\s+/g, ' ').slice(0, 500), () => '(읽지 못함)');
  e.message += `\n  [화면] ${page.url()} — ${text}`;
  throw e;
}

async function newPage(width = 1280, height = 900) {
  const ctx = await browser.newContext({ viewport: { width, height }, locale: 'ko-KR' });
  const page = await ctx.newPage();
  page.setDefaultTimeout(20_000);
  page.setDefaultNavigationTimeout(90_000); // 처음 열 때 개발 서버가 느리다
  page.on('pageerror', (e) => {
    throw e;
  });
  return { ctx, page };
}

async function signup(page, u) {
  await page.goto(`${base}/signup`);
  await page.getByLabel('아이디').fill(u.loginId);
  await page.getByLabel('닉네임').fill(u.nick);
  await page.getByLabel('비밀번호', { exact: true }).fill(u.pw);
  await page.getByLabel('비밀번호 한 번 더').fill(u.pw);
  await page.getByRole('button', { name: '가입하기' }).click();
  await expect(page.getByRole('heading', { name: /환영해요/ })).toBeVisible();
}

async function login(page, u) {
  await page.getByLabel('아이디').fill(u.loginId);
  await page.getByLabel('비밀번호', { exact: true }).fill(u.pw);
  await page.getByRole('button', { name: '로그인', exact: true }).click();
}

async function logout(page) {
  await page.goto(`${base}/profile`);
  await page.getByRole('button', { name: '로그아웃' }).filter({ visible: true }).first().click();
  await page.waitForURL(/\/login$/);
}

test('핵심 길 — 가입 → 로그인 → 글쓰기 → 상세 → 댓글 · 답글 → 공감 · 저장 → 검색 → 내 활동 → 로그아웃', async () => {
  const { ctx, page } = await newPage();
  try {
    await signup(page, A);
    await page.getByRole('link', { name: '로그인하러 가기' }).click();
    await login(page, A);
    await page.waitForURL(`${base}/`);

    // 글쓰기
    await page.getByRole('link', { name: '글쓰기' }).filter({ visible: true }).first().click();
    await page.waitForURL(/\/write/);
    await page.getByRole('group', { name: '어디에 쓸까요?' }).getByRole('button').filter({ hasNot: page.locator('[disabled]') }).first().click();
    await page.getByLabel('제목').fill(title);
    await page.getByLabel('내용').fill(body);
    await page.getByRole('button', { name: '올리기' }).click();

    // 올리면 「글을 올렸어요」 화면이 뜬다 — 「내 글 보기」로 상세로
    await page.getByRole('link', { name: '내 글 보기' }).click();
    await page.waitForURL(/\/posts\/\d+$/);
    postPath = new URL(page.url()).pathname;
    await expect(page.getByRole('heading', { name: title })).toBeVisible();
    await expect(page.getByText(body)).toBeVisible();

    // 댓글 · 답글
    await page.getByLabel('댓글 쓰기', { exact: true }).fill(comment);
    await page.getByRole('button', { name: '등록', exact: true }).click();
    await expect(page.getByText(comment)).toBeVisible();
    await page.getByRole('button', { name: '답글', exact: true }).click();
    await page.getByLabel('답글 쓰기').fill(reply);
    await page.getByLabel('답글 쓰기').press('Enter');
    await expect(page.getByText(reply)).toBeVisible();

    // 공감 · 저장
    const like = page.getByRole('button', { name: /^공감 \d+$/ }).filter({ visible: true }).first();
    await like.click();
    await expect(like).toHaveAttribute('aria-pressed', 'true');
    await page.getByRole('button', { name: '저장', exact: true }).click();
    await expect(page.getByRole('button', { name: '저장 취소' })).toBeVisible();

    // 검색
    await page.goto(`${base}/search`);
    await page.getByLabel('검색어').fill(title);
    await expect(page.getByRole('link', { name: new RegExp(title) }).first()).toBeVisible();

    // 내 활동 — 쓴 글 · 저장한 글
    await page.getByRole('link', { name: '내 정보' }).filter({ visible: true }).first().click();
    await expect(page.getByRole('heading', { name: '내 활동' })).toBeVisible();
    await expect(page.getByRole('link', { name: new RegExp(title) })).toBeVisible();
    await page.getByRole('button', { name: '저장한 글', exact: true }).click();
    await expect(page.getByRole('link', { name: new RegExp(title) })).toBeVisible();

    await logout(page);
  } catch (e) {
    await dump(page, e);
  } finally {
    await ctx.close();
  }
});

test('남의 글 신고 → 로그아웃', async () => {
  const { ctx, page } = await newPage();
  try {
    await signup(page, B);
    await page.getByRole('link', { name: '로그인하러 가기' }).click();
    await login(page, B);
    await page.waitForURL(`${base}/`);
    await page.goto(`${base}${postPath}`);
    await expect(page.getByRole('heading', { name: title })).toBeVisible();
    await page.getByRole('button', { name: '이 글 신고' }).click();
    const dlg = page.getByRole('dialog', { name: '신고하기' });
    await dlg.getByRole('button', { name: '광고 · 도배' }).click();
    await dlg.getByRole('button', { name: '신고', exact: true }).click();
    await expect(page.getByText('신고를 보냈어요')).toBeVisible();
    await logout(page);
  } catch (e) {
    await dump(page, e);
  } finally {
    await ctx.close();
  }
});

test('로그인하지 않고 막힌 화면에 가면 로그인으로 가고, 로그인하면 보려던 곳으로 돌아온다', async () => {
  const { ctx, page } = await newPage();
  try {
    await page.goto(`${base}${postPath}`);
    await page.waitForURL(/\/login$/);
    await login(page, A);
    await page.waitForURL(`${base}${postPath}`);
    await expect(page.getByRole('heading', { name: title })).toBeVisible();
  } catch (e) {
    await dump(page, e);
  } finally {
    await ctx.close();
  }
});

for (const width of [390, 1280]) {
  test(`폭 ${width}px — 주요 화면이 가로로 넘치지 않는다`, async () => {
    const { ctx, page } = await newPage(width, 800);
    const over = [];
    const check = async (label) => {
      await page.waitForLoadState('networkidle');
      const [sw, cw] = await page.evaluate(() => [document.documentElement.scrollWidth, document.documentElement.clientWidth]);
      if (sw > cw) over.push(`${label}: 내용 ${sw}px > 화면 ${cw}px`);
    };
    try {
      for (const p of ['/login', '/signup']) {
        await page.goto(`${base}${p}`);
        await check(p);
      }
      await page.goto(`${base}/login`);
      await login(page, A);
      await page.waitForURL(`${base}/`);
      await check('/ (홈)');
      for (const p of ['/boards', postPath, '/write', '/profile', '/alerts', `/search?q=${encodeURIComponent(title)}`]) {
        await page.goto(`${base}${p}`);
        await check(p === postPath ? '/posts/:id' : p.startsWith('/search') ? '/search' : p);
      }
    } finally {
      await ctx.close();
    }
    assert.deepEqual(over, [], `가로로 넘치는 화면이 있다 — ${over.join(' · ')}`);
  });
}
