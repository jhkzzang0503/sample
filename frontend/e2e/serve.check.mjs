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
  const r = spawnSync(process.execPath, [app, ...args], { cwd: front, env, encoding: 'utf8', timeout: 300_000 });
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
  assert.match(r.out, /백엔드 이\(가\) 먼저 끝났다|백엔드 이\(가\)/);
  assert.doesNotMatch(r.out, /지우지 못했다/);
  assert.deepEqual(left(), []); // DB 가 떠 있으면 Windows 에서는 폴더가 지워지지 않는다
});

test('그림 폴더 — frontend/shots 는 git 에 올라가지 않고, 올라갈 수 있는 자리는 거절한다', () => {
  assert.equal(spawnSync('git', ['-C', front, 'check-ignore', '-q', 'shots/issue1/01-login-pc.png']).status, 0);
  const r = run('--shot=src/pictures');
  assert.equal(r.status, 1, r.out);
  assert.match(r.out, /git 에 올라갈 수 있는 자리/);
  assert.deepEqual(left(), []);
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
    assert.equal(await (await fetch(`http://127.0.0.1:${other.address().port}/`)).text(), 'other');
  } finally {
    if (child.exitCode === null) run('--stop', /([a-z0-9-]+)\.localhost/.exec(out)?.[1] ?? '');
    other.close();
  }
});
