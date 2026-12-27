// 표시 낱말 [--test-canary-e2e:1129] — 운영 스타일에 들어가면 build.test.mjs 가 잡는다 (#1129)
// 어두운 테마 (#1129) — 첫 화면 · 기억 · 기기 설정. 로그인 화면이면 충분하다(로그인 없이 열린다).
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { expect } from './expect.mjs';

const base = process.env.E2E_BASE_URL;
if (!base) throw new Error('E2E_BASE_URL 이 없다 — `npm run e2e` 로 실행한다');

let browser;
after(async () => {
  await browser?.close();
});

async function open(t, colorScheme, init) {
  browser ??= await chromium.launch({ executablePath: process.env.E2E_BROWSER_PATH, headless: true });
  const ctx = await browser.newContext({ colorScheme, locale: 'ko-KR' });
  t.after(() => ctx.close());
  if (init) await ctx.addInitScript(init);
  const page = await ctx.newPage();
  page.setDefaultNavigationTimeout(90_000);
  return page;
}
const theme = (page) => page.evaluate(() => document.documentElement.dataset.theme);
/** 화면 코드를 막고 연다 — 첫 그림 전에 도는 theme.js 만으로 테마가 정해져야 깜빡이지 않는다 */
async function firstPaint(page) {
  await page.route('**/src/main.tsx', (r) => r.abort());
  await page.goto(`${base}/login`);
  const got = await theme(page);
  await page.unroute('**/src/main.tsx');
  return got;
}
const toDark = (page) => page.getByRole('button', { name: '어두운 화면으로' }).click();
const background = (page) => page.evaluate(() => getComputedStyle(document.body).backgroundColor);

test('테마 — 저장한 값이 없으면 기기 설정을 화면 코드보다 먼저 따른다', async (t) => {
  for (const scheme of ['dark', 'light']) {
    const page = await open(t, scheme);
    assert.equal(await firstPaint(page), scheme);
  }
});

test('테마 — 바꾸면 다시 열어도 유지되고 첫 화면부터 그 테마다', async (t) => {
  const page = await open(t, 'light');
  await page.goto(`${base}/login`);
  await toDark(page);
  await expect(page.getByRole('button', { name: '밝은 화면으로' })).toBeVisible();
  assert.equal(await background(page), 'rgb(12, 14, 22)');
  assert.equal(await firstPaint(page), 'dark');
  await page.reload();
  await page.getByRole('button', { name: '밝은 화면으로' }).click();
  assert.equal(await firstPaint(page), 'light');
});

test('테마 — 바꾸는 순간에는 transition 을 꺼 한 번에 바뀐다', async (t) => {
  const page = await open(t, 'light');
  await page.goto(`${base}/login`);
  await expect(page.getByRole('button', { name: '로그인', exact: true })).toBeVisible();
  const [before, during] = await page.evaluate(() => {
    const submit = document.querySelector('button[type="submit"]');
    const read = () => getComputedStyle(submit).transitionDuration;
    const first = read();
    document.querySelector('button[aria-label="어두운 화면으로"]').click();
    return [first, read()];
  });
  assert.notEqual(before, '0s');
  assert.equal(during, '0s');
  await page.waitForFunction(() => !document.documentElement.classList.contains('theme-switching'));
});

test('테마 — 저장한 값이 모르는 글이면 기기 설정을 따른다', async (t) => {
  const page = await open(t, 'dark', () => localStorage.setItem('theme', 'blue'));
  assert.equal(await firstPaint(page), 'dark');
});

test('테마 — 저장이 막힌 브라우저에서도 첫 화면이 뜨고 바꿀 수 있다', async (t) => {
  const page = await open(t, 'light', () => {
    Object.defineProperty(window, 'localStorage', {
      get() {
        throw new DOMException('blocked', 'SecurityError');
      },
    });
  });
  await page.goto(`${base}/login`);
  await expect(page.getByRole('button', { name: '로그인', exact: true })).toBeVisible();
  assert.equal(await theme(page), 'light');
  await toDark(page);
  assert.equal(await theme(page), 'dark');
});
