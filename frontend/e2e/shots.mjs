// 띄워 보기(app.mjs · #1293)의 화면 그림 — 화면마다 PC 폭(1280)과 휴대폰 폭(390)을 `<번호>-<화면>-pc|mobile.png` 로 저장한다.
// 판정하지 않는다. 옛 판에도 돌도록 화면마다의 글자를 기다리지 않고 「불러오는 중」이 사라지는 것을 기다린다.
import fs from 'node:fs';
import path from 'node:path';
import { chromium } from 'playwright-core';

const WIDTHS = [
  { suffix: 'pc', viewport: { width: 1280, height: 900 } },
  { suffix: 'mobile', viewport: { width: 390, height: 844 } },
];

/** who — 어느 계정으로 여는가(없으면 로그인 전) */
const screens = (postId) => [
  { name: 'login', path: '/login' },
  { name: 'signup', path: '/signup' },
  { name: 'home', path: '/', who: 'user' },
  { name: 'boards', path: '/boards', who: 'user' },
  { name: 'post', path: `/posts/${postId}`, who: 'user' },
  { name: 'write', path: '/write', who: 'user' },
  { name: 'edit', path: `/posts/${postId}/edit`, who: 'user' },
  { name: 'profile', path: '/profile', who: 'user' },
  { name: 'alerts', path: '/alerts', who: 'user' },
  { name: 'search', path: `/search?q=${encodeURIComponent('시험')}`, who: 'user' },
  { name: 'admin', path: '/admin', who: 'admin' },
  { name: 'notfound', path: '/no-such-page', who: 'user' },
];

async function settle(page) {
  await page.waitForLoadState('networkidle', { timeout: 30_000 });
  await page.waitForFunction(() => !document.body.innerText.includes('불러오는 중') && !document.querySelector('[aria-busy="true"]') && [...document.images].every((i) => i.complete), null, { timeout: 15_000 });
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400); // 나타나는 움직임이 끝나게
}

async function signIn(page, base, account) {
  await page.goto(`${base}/login`);
  await page.getByLabel('아이디').fill(account.loginId);
  await page.getByLabel('비밀번호', { exact: true }).fill(account.password);
  await page.getByRole('button', { name: '로그인', exact: true }).click();
  await page.waitForURL((u) => u.pathname !== '/login');
  await page.waitForLoadState('networkidle');
}

export async function takeShots({ browserPath, base, accounts, postId, dir, warn }) {
  fs.mkdirSync(dir, { recursive: true });
  const browser = await chromium.launch({ executablePath: browserPath, headless: true, handleSIGINT: false, handleSIGTERM: false, handleSIGHUP: false });
  let count = 0;
  try {
    for (const { suffix, viewport } of WIDTHS) {
      const pages = new Map();
      const pageFor = async (who = 'guest') => {
        if (!pages.has(who)) {
          const ctx = await browser.newContext({ viewport, locale: 'ko-KR', reducedMotion: 'reduce' });
          const page = await ctx.newPage();
          page.setDefaultTimeout(30_000);
          page.setDefaultNavigationTimeout(90_000); // 개발 서버는 처음 열 때 느리다
          if (who !== 'guest') await signIn(page, base, accounts[who]);
          pages.set(who, page);
        }
        return pages.get(who);
      };
      for (const [i, s] of screens(postId).entries()) {
        const file = `${String(i + 1).padStart(2, '0')}-${s.name}-${suffix}.png`;
        try {
          fs.rmSync(path.join(dir, file), { force: true }); // 이번에 못 찍으면 지난번 그림이 새것처럼 남지 않게 — 이 이름만
          const page = await pageFor(s.who);
          await page.goto(`${base}${s.path}`);
          await settle(page).catch((e) => warn(`${file}: 다 뜨기 전에 찍었을 수 있음 (${e.message.split('\n')[0]})`));
          const at = new URL(page.url()).pathname;
          if (at !== s.path.split('?')[0]) warn(`${file}: ${s.path} 가 열리지 않고 ${at} 로 옮겨짐`);
          // 긴 화면은 창을 그 높이로 늘려 찍는다 — 그냥 전체를 찍으면 아래에 붙은 줄(휴대폰 탭 줄 · 댓글 칸)이 가운데에 찍혀 글을 가린다
          const tall = await page.evaluate(() => document.documentElement.scrollHeight);
          if (tall > viewport.height) await page.setViewportSize({ width: viewport.width, height: tall });
          await page.screenshot({ path: path.join(dir, file), fullPage: true, animations: 'disabled' });
          await page.setViewportSize(viewport);
          count++;
        } catch (e) {
          warn(`${file}: 찍지 못함 (${e.message.split('\n')[0]})`);
        }
      }
      for (const page of pages.values()) await page.context().close();
    }
  } finally {
    await browser.close();
  }
  return { count, total: screens(postId).length * WIDTHS.length };
}
