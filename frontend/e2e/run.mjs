// 화면 자동 시험 실행기 (#1242) — `npm run e2e`
// 임시 PostgreSQL(pg.mjs · #1299) · 운영체제가 주는 빈 포트로 백엔드와 화면 서버를 띄우고, 시험한 뒤 자기가 띄운 것만 끈다.
// 5173 · 8080 에 떠 있는 서버는 쓰지도 끄지도 않는다. 개발용이며 `npm run build` 산출물에는 들어가지 않는다.
//
// 환경변수(모두 선택): E2E_BROWSER_PATH(브라우저 실행 파일) · E2E_BACKEND_JAR(이미 빌드한 jar — 없으면 gradlew bootJar) · E2E_KEEP=1(임시 폴더 유지) · E2E_ONLY=<시험 이름 일부>
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { findBrowser } from './browser.mjs';
import { startTempPg } from './pg.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const front = path.resolve(here, '..');
const back = path.resolve(front, '..', 'backend');
const win = process.platform === 'win32';
const t0 = Date.now();
const marks = [];
const mark = (what) => {
  const s = ((Date.now() - t0) / 1000).toFixed(1);
  marks.push([what, s]);
  console.log(`[e2e ${s}s] ${what}`);
};

const children = []; // 자기가 띄운 것만
let tmp = '';
let pg = null; // 자기가 띄운 임시 PostgreSQL

function kill(child) {
  if (!child || child.exitCode !== null || !child.pid) return;
  try {
    if (win) spawnSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
    else process.kill(-child.pid, 'SIGKILL');
  } catch {
    /* 이미 끝남 */
  }
}

let cleaned = false;
function cleanup() {
  if (cleaned) return;
  cleaned = true;
  for (const c of children) kill(c);
  if (pg) pg.stop(); // 백엔드를 끈 뒤에 · 임시 폴더를 지우기 전에
  if (tmp && process.env.E2E_KEEP !== '1') {
    for (let i = 0; i < 20; i++) {
      try {
        fs.rmSync(tmp, { recursive: true, force: true });
        break;
      } catch {
        spawnSync(process.execPath, ['-e', 'setTimeout(()=>{},300)']); // Windows 는 프로세스가 놓을 때까지 잠깐
      }
    }
    if (fs.existsSync(tmp)) console.error(`[e2e] 임시 폴더를 지우지 못했다 — 직접 지운다: ${tmp}`);
  }
}
for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
  process.on(sig, () => {
    cleanup();
    process.exit(130);
  });
}
process.on('exit', cleanup);

/** 운영체제가 주는 빈 포트 — 0 번으로 열어 받은 번호 */
function freePort() {
  return new Promise((resolve, reject) => {
    const s = net.createServer();
    s.once('error', reject);
    s.listen(0, '127.0.0.1', () => {
      const { port } = s.address();
      s.close(() => resolve(port));
    });
  });
}

async function waitLog(lines, re, label, child, ms = 120_000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (re.test(lines.join('').replace(/\x1b\[[0-9;]*m/g, ''))) return; // 색 표시 글자는 뺀다
    if (child.exitCode !== null) throw new Error(`${label} 이(가) 먼저 끝났다 (종료 코드 ${child.exitCode}) — 포트를 뺏겼을 수 있다`);
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error(`${label} 이(가) 자기 포트로 떴다는 출력이 ${ms / 1000}초 안에 없다`);
}

async function waitHttp(url, label, child, ms = 120_000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (child.exitCode !== null) throw new Error(`${label} 이(가) 먼저 끝났다 (종료 코드 ${child.exitCode}) — 위 출력을 본다`);
    try {
      const r = await fetch(url, { signal: AbortSignal.timeout(2000) });
      if (r.status < 500) return;
    } catch {
      /* 아직 */
    }
    await new Promise((r) => setTimeout(r, 400));
  }
  throw new Error(`${label} 이(가) ${ms / 1000}초 안에 뜨지 않았다 (${url})`);
}

/** 레포의 tools/ 에 JDK 가 있으면 먼저 쓴다(원래 레포 폴더의 것 포함) — 없으면 PC 의 JAVA_HOME · PATH */
function toolsJavaHome() {
  const roots = [path.resolve(front, '..')];
  const common = spawnSync('git', ['-C', front, 'rev-parse', '--path-format=absolute', '--git-common-dir'], { encoding: 'utf8' });
  if (common.status === 0) roots.push(path.dirname(common.stdout.trim()));
  for (const r of roots) {
    const dir = path.join(r, 'tools');
    if (!fs.existsSync(dir)) continue;
    for (const d of fs.readdirSync(dir)) {
      if (d.startsWith('jdk') && fs.existsSync(path.join(dir, d, 'bin', win ? 'java.exe' : 'java'))) return path.join(dir, d);
    }
  }
  return process.env.JAVA_HOME || '';
}

function run(cmd, args, opts) {
  const r = spawnSync(cmd, args, { stdio: 'inherit', ...opts });
  if (r.status !== 0) throw new Error(`${cmd} ${args.join(' ')} 실패 (종료 코드 ${r.status})`);
}

async function main() {
  const browser = findBrowser();
  mark(`브라우저: ${browser}`);

  const javaHome = toolsJavaHome();
  const env = { ...process.env };
  // 개발자의 설정이 임시 DB 대신 쓰이지 않게 지운다(대소문자 구분 없이 — Windows 는 Path 일 수 있다)
  for (const k of Object.keys(env)) if (/^(SPRING_DATASOURCE_.*|SPRING_APPLICATION_JSON|SERVER_PORT|BOARD_.*)$/i.test(k)) delete env[k];
  if (javaHome) {
    const pk = Object.keys(env).find((k) => k.toLowerCase() === 'path') || 'PATH'; // 실제 키에 붙인다
    env.JAVA_HOME = javaHome;
    env[pk] = `${path.join(javaHome, 'bin')}${path.delimiter}${env[pk] || ''}`;
  }

  // 1. 백엔드 jar — 이미 있으면(E2E_BACKEND_JAR) 쓰고, 없으면 bootJar
  let jar = process.env.E2E_BACKEND_JAR;
  if (!jar) {
    run(win ? `"${path.join(back, 'gradlew.bat')}"` : path.join(back, 'gradlew'), ['bootJar', '-q', '--no-daemon'], { cwd: back, env, shell: win });
    const libs = path.join(back, 'build', 'libs');
    const jars = fs.readdirSync(libs).filter((f) => f.endsWith('.jar') && !f.endsWith('-plain.jar'));
    if (jars.length !== 1) throw new Error(`backend/build/libs 에서 실행 jar 를 하나로 고르지 못함: ${jars.join(', ') || '없음'}`);
    jar = path.join(libs, jars[0]);
  }
  mark('백엔드 jar 준비');

  // 2. 임시 PostgreSQL · 사진 폴더(레포 밖) · 빈 포트
  tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'board-e2e-'));
  pg = startTempPg({ dir: path.join(tmp, 'pg'), port: await freePort(), env });
  mark('임시 PostgreSQL 뜸');
  const bport = await freePort();
  const fport = await freePort();
  const backendUrl = `http://127.0.0.1:${bport}`;
  const baseUrl = `http://127.0.0.1:${fport}`;

  const be = spawn('java', ['-jar', jar, `--server.port=${bport}`, '--server.address=127.0.0.1'], {
    env: { ...env, BOARD_DB_URL: pg.url, BOARD_DB_USER: pg.user, BOARD_UPLOAD_PATH: path.join(tmp, 'img'), BOARD_ADMIN_LOGIN_IDS: '' },
    stdio: ['ignore', 'pipe', 'pipe'],
    detached: !win,
  });
  children.push(be);
  const beLog = [];
  for (const s of [be.stdout, be.stderr]) s.on('data', (d) => beLog.push(String(d)));
  be.on('exit', (code) => {
    if (code) console.error(beLog.slice(-40).join(''));
  });
  // 포트를 뺏겨 남의 서버가 대답하는 것을 막는다 — 자기 자바가 그 포트로 떴다고 출력한 것을 먼저 본다
  await waitLog(beLog, new RegExp(`started on port[^\\n]*\\b${bport}\\b`, 'i'), '백엔드', be);
  await waitHttp(`${backendUrl}/api/auth/me`, '백엔드', be);
  mark(`백엔드 뜸 (${bport})`);

  // 3. 화면 서버 — 포트를 뺏겨 못 뜨면 strictPort 로 실패한다
  const fe = spawn(process.execPath, [path.join(front, 'node_modules', 'vite', 'bin', 'vite.js'), '--host', '127.0.0.1', '--strictPort'], {
    cwd: front,
    env: { ...env, E2E_FRONT_PORT: String(fport), E2E_BACKEND_URL: backendUrl },
    stdio: ['ignore', 'pipe', 'pipe'],
    detached: !win,
  });
  children.push(fe);
  const feLog = [];
  for (const s of [fe.stdout, fe.stderr]) s.on('data', (d) => feLog.push(String(d)));
  fe.on('exit', (code) => {
    if (code) console.error(feLog.slice(-40).join(''));
  });
  await waitLog(feLog, new RegExp(`127\\.0\\.0\\.1:${fport}`), '화면 서버', fe);
  await waitHttp(`${baseUrl}/api/auth/me`, '화면 서버(백엔드로 이어지는지까지)', fe);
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
    env: { ...env, E2E_BASE_URL: baseUrl, E2E_BROWSER_PATH: browser },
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
