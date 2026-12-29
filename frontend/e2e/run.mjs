// 화면 자동 시험 실행기 (#1242) — `npm run e2e`
// 임시 PostgreSQL(pg.mjs · #1299) · 운영체제가 주는 빈 포트로 백엔드와 화면 서버를 띄우고, 시험한 뒤 자기가 띄운 것만 끈다.
// 5173 · 8080 에 떠 있는 서버는 쓰지도 끄지도 않는다. 개발용이며 `npm run build` 산출물에는 들어가지 않는다.
//
// 환경변수(모두 선택): E2E_BROWSER_PATH(브라우저 실행 파일) · E2E_BACKEND_JAR(이미 빌드한 jar — 없으면 gradlew bootJar) · E2E_KEEP=1(임시 폴더 유지) · E2E_ONLY=<시험 이름 일부>
import { spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import { once } from 'node:events';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { findBrowser } from './browser.mjs';
import { buildJar, childEnv, cleanup, ended, freePort, guard, makeTmp, startBackend, startFront, startPg, stopChild } from './serve.mjs';
import { apiSession, rid } from './ui.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const front = path.resolve(here, '..');
const back = path.resolve(front, '..', 'backend');
const t0 = Date.now();
const marks = [];
const mark = (what) => {
  const s = ((Date.now() - t0) / 1000).toFixed(1);
  marks.push([what, s]);
  console.log(`[e2e ${s}s] ${what}`);
};

guard({ label: 'e2e', keep: process.env.E2E_KEEP === '1' });

async function main() {
  const browser = findBrowser();
  mark(`브라우저: ${browser}`);

  const env = childEnv();

  // 1. 백엔드 jar — 이미 있으면(E2E_BACKEND_JAR) 쓰고, 없으면 bootJar
  const jar = process.env.E2E_BACKEND_JAR || buildJar(back, env);
  mark('백엔드 jar 준비');

  // 2. 임시 PostgreSQL · 사진 폴더(레포 밖) · 빈 포트
  const tmp = makeTmp(path.join(os.tmpdir(), 'board-e2e-'));
  const pg = await startPg(env);
  mark('임시 PostgreSQL 뜸');
  const bport = await freePort();
  const fport = await freePort();
  const backendUrl = `http://127.0.0.1:${bport}`;
  const baseUrl = `http://127.0.0.1:${fport}`;

  const beEnv = { ...env, BOARD_DB_URL: pg.url, BOARD_DB_USER: pg.user, BOARD_UPLOAD_PATH: path.join(tmp, 'img'), BOARD_ADMIN_LOGIN_IDS: '' };
  const first = await startBackend({ jar, port: bport, env: beEnv });
  mark(`백엔드 뜸 (${bport})`);

  // 시험용 관리자 (#1492) — 관리자 목록에 든 아이디는 가입이 안 된다. 가입한 뒤 목록을 넣고 한 번 다시 띄운다(app.mjs 와 같은 길).
  // 비밀번호는 실행마다 새로 만들어 시험 프로그램의 환경으로만 넘긴다
  const admin = { loginId: `e2e_adm_${rid()}`, nick: `관리${rid()}`, pw: `Pw${crypto.randomBytes(9).toString('base64url')}9` };
  await (await apiSession(backendUrl, admin)).dispose();
  const gone = ended(first) ? null : once(first, 'exit', { signal: AbortSignal.timeout(30_000) }); // 포트가 풀린 뒤에 다시 띄운다
  stopChild(first);
  try {
    await gone;
  } catch {
    throw new Error(`첫 백엔드(프로그램 번호 ${first.pid})가 30초 안에 꺼지지 않아 다시 띄우지 못했다`);
  }
  await startBackend({ jar, port: bport, env: { ...beEnv, BOARD_ADMIN_LOGIN_IDS: admin.loginId } });
  mark('시험용 관리자를 넣고 백엔드 다시 뜸');

  // 3. 화면 서버
  await startFront({ dir: front, port: fport, backendUrl, env });
  // 처음 열 때 vite 가 소스를 한꺼번에 변환해 느리다 — 시험 전에 한 번 미리 열어 둔다
  await fetch(`${baseUrl}/`).then((r) => r.text());
  await fetch(`${baseUrl}/src/main.tsx`).then((r) => r.text());
  mark(`화면 서버 뜸 (${fport})`);

  // 4. 시험
  const files = fs.readdirSync(here).filter((f) => f.endsWith('.test.mjs')).map((f) => path.join(here, f));
  const t = spawnSync(process.execPath, ['--test', '--test-reporter=tap', '--test-concurrency=1', ...(process.env.E2E_ONLY ? ['--test-name-pattern', process.env.E2E_ONLY] : []), ...files], {
    stdio: ['ignore', 'pipe', 'inherit'],
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    env: { ...env, E2E_BASE_URL: baseUrl, E2E_BROWSER_PATH: browser, E2E_ADMIN_ID: admin.loginId, E2E_ADMIN_PW: admin.pw },
  });
  process.stdout.write(t.stdout || '');
  mark(`시험 끝 (종료 코드 ${t.status})`);
  // 고른 이름에 맞는 시험이 없어 0개를 돌리고 통과하는 것을 막는다
  // 이름이 안 맞으면 파일 단위로만 「통과」가 찍힌다 — 파일 이름이 아닌 시험(건너뜀 제외)만 센다
  const ran = (t.stdout || '').split(/\r?\n/).filter((l) => /^ok \d+ - /.test(l) && !/\.test\.mjs\s*$/.test(l) && !/# (SKIP|TODO)/i.test(l)).length;
  if (t.status === 0 && ran === 0) {
    console.error(`[e2e] 돌린 시험이 0개다${process.env.E2E_ONLY ? ` — E2E_ONLY=${process.env.E2E_ONLY} 에 맞는 시험이 없다` : ''}`);
    return 1;
  }
  return t.status ?? 1;
}

let code = 1;
try {
  code = await main();
} catch (e) {
  console.error(`[e2e] 실패: ${e.message}`);
}
cleanup();
const sum = marks.map(([w, s]) => `${s}s ${w}`).join(' | ');
console.log(`[e2e] ${code === 0 ? '통과' : '실패'} — 단계별 누적 시간: ${sum}`);
process.exit(code);
