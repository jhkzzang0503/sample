// 띄워 보기(app.mjs · #1293)의 끄기 · 실패 · 거절 확인 — `npm run app:check`. 화면 자동 시험(*.test.mjs)에 넣지 않아 `npm run e2e` 시간은 늘지 않는다.
// 임시 폴더를 따로 정해(TEMP · TMP · TMPDIR) 돌리므로 이 PC 에 띄워 둔 다른 것은 보지도 끄지도 않는다. tools/pgsql · JDK 가 필요하다(e2e 와 같다).
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { findBrowser } from './browser.mjs';
import { takeShots } from './shots.mjs';
import { sumsFromRelease, verify } from './sums.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const front = path.resolve(here, '..');
const app = path.join(here, 'app.mjs');
let box = '';
let env;

before(() => {
  box = fs.mkdtempSync(path.join(os.tmpdir(), 'board-check-'));
  env = { ...process.env, TEMP: box, TMP: box, TMPDIR: box, INIT_CWD: front };
});
after(() => fs.rmSync(box, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }));

const run = (...args) => {
  const r = spawnSync(process.execPath, [app, ...args], { cwd: front, env, encoding: 'utf8', timeout: 180_000 });
  return { status: r.status, out: `${r.stdout}${r.stderr}` };
};
const left = () => fs.readdirSync(box).filter((d) => d.startsWith('board-app-'));
const open = (port) =>
  new Promise((resolve) => {
    const s = net.connect(port, '127.0.0.1', () => {
      s.destroy();
      resolve(true);
    });
    s.on('error', () => resolve(false));
  });

/** 산출물 폴더 — 화면 묶음은 진짜, jar 는 실행할 수 없는 것. badSum 이면 해시를 틀리게 적는다 */
function artifacts(name, { badSum = false } = {}) {
  const dir = path.join(box, name);
  fs.mkdirSync(path.join(dir, 'dist'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'dist', 'index.html'), '<!doctype html>');
  fs.writeFileSync(path.join(dir, 'board-demo-backend.jar'), 'jar 가 아니다');
  assert.equal(spawnSync('tar', ['-czf', 'board-demo-frontend.tar.gz', '-C', 'dist', '.'], { cwd: dir }).status, 0);
  const sum = (f) => crypto.createHash('sha256').update(fs.readFileSync(path.join(dir, f))).digest('hex');
  const lines = ['board-demo-backend.jar', 'board-demo-frontend.tar.gz'].map((f) => `${badSum ? '0'.repeat(64) : sum(f)} *${f}`);
  fs.writeFileSync(path.join(dir, 'SHA256SUMS.txt'), `${lines.join('\n')}\n`);
  return dir;
}

test('산출물의 해시가 다르면 아무것도 만들지 않고 멈춘다', () => {
  const r = run('--from', artifacts('bad', { badSum: true }));
  assert.equal(r.status, 1, r.out);
  assert.match(r.out, /SHA256SUMS\.txt 와 다르다/);
  assert.deepEqual(left(), []);
});

test('태그 — Release 본문의 sha256 줄이 맞으면 통과 · 다르거나 줄이 없으면 멈춘다', () => {
  const dir = artifacts('release');
  const line = (f, sum) => `  - ${f} · 12 KB · sha256 ${sum ?? crypto.createHash('sha256').update(fs.readFileSync(path.join(dir, f))).digest('hex')}`;
  const body = (...lines) => ['## QAS-20000101-01', '- 산출물', ...lines, '- 반영: ______'].join('\r\n');
  const [jar, web] = ['board-demo-backend.jar', 'board-demo-frontend.tar.gz'];
  verify(dir, sumsFromRelease(body(line(jar), line(web))), 'Release 본문');
  assert.throws(() => verify(dir, sumsFromRelease(body(line(jar, '0'.repeat(64)), line(web))), 'Release 본문'), /와 다르다/);
  assert.throws(() => sumsFromRelease(body(line(jar))), /frontend\.tar\.gz 의 sha256 줄을 읽지 못했다/);
  assert.throws(() => sumsFromRelease(body(line(jar, 'abc'), line(web))), /backend\.jar 의 sha256 줄을 읽지 못했다/);
});

test('띄우다 실패하면(DB 는 뜬 뒤) 남는 것이 없다', () => {
  const r = run('--from', artifacts('broken'));
  assert.equal(r.status, 1, r.out);
  assert.match(r.out, /임시 PostgreSQL 뜸/);
  assert.match(r.out, /실패: 백엔드 이\(가\) 먼저 끝났다/);
  assert.doesNotMatch(r.out, /지우지 못했다/);
  assert.deepEqual(left(), []);
});

test('그림 폴더 — frontend/shots 는 git 에 올라가지 않고, 올라갈 수 있는 자리는 거절한다', () => {
  assert.equal(spawnSync('git', ['-C', front, 'check-ignore', '-q', 'shots/issue1/01-login-pc.png']).status, 0);
  const r = run('--shot=src/pictures');
  assert.equal(r.status, 1, r.out);
  assert.match(r.out, /git 에 올라갈 수 있는 자리/);
  assert.deepEqual(left(), []);
});

/** 실행 목록에만 있는 가짜 실행 — pid 는 그 실행의 실행기라고 적힌 프로그램 */
function fakeRun(name, start) {
  const dir = fs.mkdtempSync(path.join(box, 'board-app-'));
  const child = start(path.join(dir, 'stop'));
  fs.writeFileSync(path.join(dir, 'run.json'), JSON.stringify({ name, pid: child.pid, url: '', pids: [] }));
  return { dir, child };
}

test('없는 드라이브를 그림 폴더로 주면 멈춘다', { skip: process.platform !== 'win32' }, () => {
  const drive = [...'ZYXWVUTSRQ'].find((d) => !fs.existsSync(`${d}:\\`));
  assert.ok(drive, '비어 있는 드라이브 글자가 없다');
  const r = run(`--shot=${drive}:\\pictures`);
  assert.equal(r.status, 1, r.out);
  assert.match(r.out, /드라이브가 없음/);
  assert.deepEqual(left(), []);
});

test('--stop — 실행기가 끝났어도 임시 폴더가 남으면 껐다고 하지 않는다', () => {
  // 끄기 요청을 보면 치우지 않고 끝나는 실행기
  const fake = fakeRun('messy', (flag) => spawn(process.execPath, ['-e', "const fs=require('node:fs');setInterval(()=>{if(fs.existsSync(process.argv[1]))process.exit(0)},100);setTimeout(()=>process.exit(1),60000)", flag]));
  try {
    const r = run('--stop', 'messy');
    assert.equal(r.status, 1, r.out);
    assert.ok(r.out.includes(`남은 폴더 ${fake.dir}`), r.out);
    assert.doesNotMatch(r.out, /껐다:/);
  } finally {
    fake.child.kill();
    fs.rmSync(fake.dir, { recursive: true, force: true });
  }
});

test('실행기 번호를 다른 프로그램이 쓰고 있으면 도는 것으로 보지 않는다', () => {
  const fake = fakeRun('stale', () => (process.platform === 'win32' ? spawn('ping', ['-n', '60', '127.0.0.1'], { stdio: 'ignore' }) : spawn('sleep', ['60'])));
  try {
    const r = run('--stop', 'stale');
    assert.match(r.out, /「stale」 로 띄운 것이 없다/);
    assert.match(r.out, /남은 것 「stale」/);
    assert.equal(fs.existsSync(path.join(fake.dir, 'stop')), false);
  } finally {
    fake.child.kill();
    fs.rmSync(fake.dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  }
});

test('다시 찍다가 실패한 화면은 지난번 그림이 남지 않는다 — 다른 파일은 두고', { timeout: 180_000 }, async () => {
  const dir = path.join(box, 'pictures');
  fs.mkdirSync(dir);
  for (const f of ['01-login-pc.png', '03-home-mobile.png', 'mine.png']) fs.writeFileSync(path.join(dir, f), '지난번');
  const closed = http.createServer();
  await new Promise((r) => closed.listen(0, '127.0.0.1', r));
  const { port } = closed.address();
  await new Promise((r) => closed.close(r)); // 아무도 듣지 않는 포트
  const account = { loginId: 'x', password: 'x' };
  const r = await takeShots({ browserPath: findBrowser(), base: `http://127.0.0.1:${port}`, accounts: { user: account, admin: account }, postId: 1, dir, warn: () => {} });
  assert.equal(r.count, 0);
  assert.deepEqual(fs.readdirSync(dir), ['mine.png']);
});

test('띄우고 끄면 자기 것만 꺼진다 — 이름 없이 --stop 은 끄지 않고, 비밀번호는 찍지 않는다', { timeout: 600_000 }, async () => {
  const other = http.createServer((q, s) => s.end('other'));
  await new Promise((r) => other.listen(0, '127.0.0.1', r));
  let out = '';
  const child = spawn(process.execPath, [app], { cwd: front, env, stdio: ['ignore', 'pipe', 'pipe'] });
  for (const s of [child.stdout, child.stderr]) s.on('data', (d) => (out += d));
  const done = new Promise((r) => child.on('exit', r));
  try {
    while (!out.includes('[app] 끄기:')) {
      assert.equal(child.exitCode, null, out);
      await new Promise((r) => setTimeout(r, 500));
    }
    const [, name, port] = /떴다: http:\/\/([a-z0-9-]+)\.localhost:(\d+)/.exec(out);
    const [, accountFile] = /비밀번호는 파일에: (.+)/.exec(out);
    const passwords = fs.readFileSync(accountFile.trim(), 'utf8').split('\n').slice(1).filter(Boolean).map((l) => l.split(' ')[1]);
    assert.ok(passwords.length >= 2);
    for (const p of passwords) assert.ok(!out.includes(p), '비밀번호가 출력에 있다');
    assert.equal(await open(Number(port)), true);

    const list = run('--stop');
    assert.equal(list.status, 1, list.out);
    assert.match(list.out, new RegExp(name));
    assert.equal(child.exitCode, null);

    const stopped = run('--stop', name);
    assert.equal(stopped.status, 0, stopped.out);
    assert.equal(await done, 0, out);
    assert.equal(await open(Number(port)), false);
    assert.deepEqual(left(), []);
    assert.deepEqual(fs.readdirSync(box).filter((d) => d.startsWith('tomcat')), []); // 강제로 끈 자바가 남기는 폴더
    assert.equal(await (await fetch(`http://127.0.0.1:${other.address().port}/`)).text(), 'other');
  } finally {
    if (child.exitCode === null) run('--stop', /([a-z0-9-]+)\.localhost/.exec(out)?.[1] ?? '');
    other.close();
  }
});
