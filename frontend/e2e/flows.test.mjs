// 화면 자동 시험의 빈 자리 (#1492) — 사진 올리기 · 신고 처리 · 이용 정지 · 끊긴 로그인 뒤 쓰던 글 되살리기. 실행은 `npm run e2e`.
// 요소는 글자 · 역할로 잡는다 — 화면 문구가 바뀌면 여기를 같이 고친다. 시험마다 자기 계정 · 글을 만들어 따로 돌 수 있다.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { expect } from './expect.mjs';
import { adminUser, apiSession, dump, login, mkUser, newWindow, rid, writePost } from './ui.mjs';

const base = process.env.E2E_BASE_URL;
if (!base) throw new Error('E2E_BASE_URL 이 없다 — `npm run e2e` 로 실행한다');

// 1×1 PNG — 서버가 앞부분 · 크기를 읽고, 브라우저가 실제로 그릴 수 있는 가장 작은 사진
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');

let browser;
after(async () => {
  await browser?.close();
});

/** 새 창 여럿을 여는 시험 — 끝나면 모두 닫고, 실패하면 창마다 화면을 보여 준다 */
async function scenario(fn) {
  browser ??= await chromium.launch({ executablePath: process.env.E2E_BROWSER_PATH, headless: true });
  const windows = [];
  const sessions = [];
  const open = async (user) => {
    const w = await newWindow(browser);
    windows.push(w);
    if (user) {
      await w.page.goto(`${base}/login`);
      await login(w.page, user);
      await w.page.waitForURL(`${base}/`);
    }
    return w;
  };
  const api = async (user, opts) => {
    const s = await apiSession(base, user, opts);
    sessions.push(s);
    return s;
  };
  try {
    await fn({ open, api });
  } catch (e) {
    for (const { page } of windows) await dump(page, e).catch(() => {});
    throw e;
  } finally {
    for (const s of sessions) await s.dispose();
    for (const { ctx } of windows) await ctx.close();
  }
}

async function openWrite(page) {
  await page.getByRole('link', { name: '글쓰기' }).filter({ visible: true }).first().click();
  await page.waitForURL(/\/write/);
}

async function fillPost(page, title, content) {
  await page.getByLabel('제목').fill(title);
  await page.getByLabel('내용').fill(content);
}

async function assertKept(page, title, content) {
  assert.equal(await page.getByLabel('제목').inputValue(), title, '쓰던 제목이 남아 있지 않다');
  assert.equal(await page.getByLabel('내용').inputValue(), content, '쓰던 내용이 남아 있지 않다');
}

test('사진 — 골라 올리면 글 상세에 그 사진이 실제로 그려진다', () =>
  scenario(async ({ open, api }) => {
    const me = mkUser();
    await api(me);
    const { page } = await open(me);
    const title = `사진 글 ${rid()}`;
    await openWrite(page);
    await fillPost(page, title, '사진을 붙인 글');
    await page.locator('input[type=file]').setInputFiles({ name: 'dot.png', mimeType: 'image/png', buffer: PNG });
    await expect(page.getByRole('img', { name: '넣은 사진 1' })).toBeVisible();
    await page.getByRole('button', { name: '올리기' }).click(); // 사진을 올리는 동안은 눌리지 않아, 눌릴 때까지 기다린다
    await page.getByRole('link', { name: '내 글 보기' }).click();
    await page.waitForURL(/\/posts\/\d+$/);
    const img = page.getByRole('img', { name: `${title} 사진 1` });
    await expect(img).toBeVisible();
    assert.match(await img.getAttribute('src'), /^\/api\/images\//, '서버에 올라간 사진 주소가 아니다');
    await img.scrollIntoViewIfNeeded();
    await page.waitForFunction((el) => el.complete && el.naturalWidth > 0, await img.elementHandle());
  }));

test('사진 — 받지 않는 파일을 고르면 안내가 보이고 쓰던 제목 · 내용은 남는다', () =>
  scenario(async ({ open, api }) => {
    const me = mkUser();
    await api(me);
    const { page } = await open(me);
    const title = `거절 글 ${rid()}`;
    const content = `거절 본문 ${rid()}`;
    await openWrite(page);
    await fillPost(page, title, content);
    await page.locator('input[type=file]').setInputFiles({ name: 'memo.txt', mimeType: 'text/plain', buffer: Buffer.from('사진이 아니다') });
    await expect(page.getByRole('alert').filter({ hasText: 'jpg · png · webp 사진만 올릴 수 있어요' })).toBeVisible();
    await expect(page.getByText('사진 0 / 3')).toBeVisible();
    await assertKept(page, title, content);
  }));

test('신고 — 회원이 신고한 글을 관리자가 숨기면 다른 회원에게 보이지 않는다', () =>
  scenario(async ({ open, api }) => {
    const [author, reporter, other] = [mkUser(), mkUser(), mkUser()];
    const token = `숨김${rid()}`;
    const writer = await api(author);
    const post = await writePost(writer, `${token} 신고할 글`);
    await writePost(writer, `${token} 남는 글`); // 목록이 떴다는 기준
    await api(reporter);
    await api(other);

    const viewer = (await open(other)).page;
    await viewer.goto(`${base}/posts/${post.id}`);
    await expect(viewer.getByRole('heading', { name: `${token} 신고할 글` })).toBeVisible();

    const rep = (await open(reporter)).page;
    await rep.goto(`${base}/posts/${post.id}`);
    await rep.getByRole('button', { name: '이 글 신고' }).click();
    const dlg = rep.getByRole('dialog', { name: '신고하기' });
    await dlg.getByRole('button', { name: '광고 · 도배' }).click();
    await dlg.getByRole('button', { name: '신고', exact: true }).click();
    await expect(rep.getByText('신고를 보냈어요')).toBeVisible();

    const admin = (await open(adminUser())).page;
    await admin.goto(`${base}/admin`);
    const row = admin.getByRole('row', { name: new RegExp(`${token} 신고할 글`) });
    await row.getByRole('button', { name: '숨기기' }).click();
    await expect(row.getByText('숨김', { exact: true })).toBeVisible();

    await viewer.reload();
    await expect(viewer.getByText('글이 없습니다')).toBeVisible();
    await viewer.goto(`${base}/search?q=${encodeURIComponent(token)}`);
    await expect(viewer.getByRole('link', { name: new RegExp(`${token} 남는 글`) })).toBeVisible();
    assert.equal(await viewer.getByRole('link', { name: new RegExp(`${token} 신고할 글`) }).count(), 0, '숨긴 글이 검색에 나온다');
  }));

test('이용 정지 — 정지된 회원은 글을 쓸 수 없고 로그인 화면에 정지 안내가 보인다', () =>
  scenario(async ({ open, api }) => {
    const me = mkUser();
    await api(me);
    const { page } = await open(me);
    const title = `정지 뒤 글 ${rid()}`;
    await openWrite(page);
    await fillPost(page, title, '정지된 뒤에 올리는 글');

    const admin = (await open(adminUser())).page;
    await admin.goto(`${base}/admin`);
    await admin.getByRole('button', { name: '회원', exact: true }).click();
    await admin.getByLabel('닉네임으로 찾기').fill(me.nick);
    await admin.getByRole('button', { name: '찾기', exact: true }).click();
    const row = admin.getByRole('row', { name: new RegExp(me.nick) });
    await row.getByRole('button', { name: '이용 정지' }).click();
    await expect(row.getByRole('button', { name: '정지 풀기' })).toBeVisible();

    await page.getByRole('button', { name: '올리기' }).click();
    await page.waitForURL(/\/login$/);
    await expect(page.getByRole('status').filter({ hasText: '이용이 정지된 계정입니다' })).toBeVisible();
    assert.equal(await page.getByText('로그인이 끝나 다시 로그인해 주세요').count(), 0, '정지인데 다시 로그인하라는 안내가 나온다');
    await login(page, me);
    await expect(page.getByRole('alert').filter({ hasText: '이용이 정지된 계정입니다' })).toBeVisible();
    const check = await api(adminUser(), { join: false });
    const found = await check.send('GET', `/api/posts/search?q=${encodeURIComponent(title)}`);
    assert.equal(found.content.length, 0, '정지된 회원의 글이 올라갔다');
  }));

test('되살리기 — 로그인이 끊긴 채 올리면 로그인으로 가고, 다시 로그인하면 쓰던 제목 · 내용이 되살아난다', () =>
  scenario(async ({ open, api }) => {
    const me = mkUser();
    await api(me);
    const { ctx, page } = await open(me);
    const title = `되살릴 글 ${rid()}`;
    const content = `되살릴 본문 ${rid()}`;
    await openWrite(page);
    await fillPost(page, title, content);
    await ctx.clearCookies(); // 로그인이 끊긴 상태
    await page.getByRole('button', { name: '올리기' }).click();
    await page.waitForURL(/\/login$/);
    await expect(page.getByText('로그인이 끝나 다시 로그인해 주세요')).toBeVisible();
    await login(page, me);
    await page.waitForURL(/\/write$/);
    await expect(page.getByText('로그인이 끝나기 전에 쓰던 글을 되살렸습니다')).toBeVisible();
    await assertKept(page, title, content);
  }));
