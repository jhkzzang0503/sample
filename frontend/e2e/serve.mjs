// 앱을 임시로 띄우고 끄는 코드 (#1242 · #1293 에서 run.mjs 에서 옮김) — 화면 자동 시험(run.mjs)과 띄워 보기(app.mjs)가 함께 쓴다.
// 운영체제가 주는 빈 포트 · 임시 PostgreSQL(pg.mjs) · 임시 폴더를 쓰고, 자기가 띄운 것만 끈다. 모두 127.0.0.1 에서만 받는다.
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { startTempPg } from './pg.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const front = path.resolve(here, '..');
const win = process.platform === 'win32';

const children = []; // 자기가 띄운 것만
let tmp = '';
let pg = null; // 자기가 띄운 임시 PostgreSQL

/** 끝났는가 — 신호로 끝난 것은 exitCode 가 비고 signalCode 만 찬다 */
export const ended = (child) => child.exitCode !== null || child.signalCode !== null;

function kill(child) {
  if (!child || ended(child) || !child.pid) return;
  try {
    if (win) spawnSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
    else process.kill(-child.pid, 'SIGKILL');
  } catch {
    /* 이미 끝남 */
  }
}

let cleaned = false;
let keepTmp = false;
let tag = 'e2e';
export function cleanup() {
  if (cleaned) return;
  cleaned = true;
  for (const c of children) kill(c);
  if (pg) pg.stop(); // 백엔드를 끈 뒤에 · 임시 폴더를 지우기 전에
  if (tmp && !keepTmp) {
    for (let i = 0; i < 20; i++) {
      try {
        fs.rmSync(tmp, { recursive: true, force: true });
        break;
      } catch {
        spawnSync(process.execPath, ['-e', 'setTimeout(()=>{},300)']); // Windows 는 프로세스가 놓을 때까지 잠깐
      }
    }
    if (fs.existsSync(tmp)) console.error(`[${tag}] 임시 폴더를 지우지 못했다 — 직접 지운다: ${tmp}`);
  }
}

/** 끊기거나 끝날 때 치우게 걸어 둔다. label = 안내 앞머리 · keep = 임시 폴더를 남김 */
export function guard({ label, keep }) {
  tag = label;
  keepTmp = keep;
  for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
    process.on(sig, () => {
      cleanup();
      process.exit(130);
    });
  }
  process.on('exit', cleanup);
}

/** 운영체제가 주는 빈 포트 — 0 번으로 열어 받은 번호 */
export function freePort() {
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
    if (ended(child)) throw new Error(`${label} 이(가) 먼저 끝났다 (종료 코드 ${child.exitCode ?? child.signalCode}) — 포트를 뺏겼을 수 있다`);
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error(`${label} 이(가) 자기 포트로 떴다는 출력이 ${ms / 1000}초 안에 없다`);
}

async function waitHttp(url, label, child, ms = 120_000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (ended(child)) throw new Error(`${label} 이(가) 먼저 끝났다 (종료 코드 ${child.exitCode ?? child.signalCode}) — 위 출력을 본다`);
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

/** 자식에게 줄 환경 — 개발자의 설정이 임시 DB 대신 쓰이지 않게 지우고, tools/ 의 JDK 를 앞에 둔다 */
export function childEnv() {
  const javaHome = toolsJavaHome();
  const env = { ...process.env };
  // 개발자의 설정이 임시 DB 대신 쓰이지 않게 지운다(대소문자 구분 없이 — Windows 는 Path 일 수 있다)
  for (const k of Object.keys(env)) if (/^(SPRING_DATASOURCE_.*|SPRING_APPLICATION_JSON|SERVER_PORT|BOARD_.*)$/i.test(k)) delete env[k];
  if (javaHome) {
    const pk = Object.keys(env).find((k) => k.toLowerCase() === 'path') || 'PATH'; // 실제 키에 붙인다
    env.JAVA_HOME = javaHome;
    env[pk] = `${path.join(javaHome, 'bin')}${path.delimiter}${env[pk] || ''}`;
  }
  return env;
}

function run(cmd, args, opts) {
  const r = spawnSync(cmd, args, { stdio: 'inherit', ...opts });
  if (r.status !== 0) throw new Error(`${cmd} ${args.join(' ')} 실패 (종료 코드 ${r.status})`);
}

/** back 폴더에서 bootJar 를 돌리고 나온 실행 jar 경로 */
export function buildJar(back, env) {
  run(win ? `"${path.join(back, 'gradlew.bat')}"` : path.join(back, 'gradlew'), ['bootJar', '-q', '--no-daemon'], { cwd: back, env, shell: win });
  const libs = path.join(back, 'build', 'libs');
  const jars = fs.readdirSync(libs).filter((f) => f.endsWith('.jar') && !f.endsWith('-plain.jar'));
  if (jars.length !== 1) throw new Error(`backend/build/libs 에서 실행 jar 를 하나로 고르지 못함: ${jars.join(', ') || '없음'}`);
  return path.join(libs, jars[0]);
}

/** 이번 실행의 임시 폴더(레포 밖) — cleanup 이 지운다 */
export function makeTmp(prefix) {
  tmp = fs.mkdtempSync(prefix);
  return tmp;
}

export async function startPg(env) {
  pg = startTempPg({ dir: path.join(tmp, 'pg'), port: await freePort(), env });
  return pg;
}

/** 띄워 둔 것 하나를 끈다(다시 띄울 때) */
export function stopChild(child) {
  child.expected = true;
  kill(child);
}

/** 자기가 띄운 것의 프로그램 번호 — 띄워 보기가 「남은 것」을 알릴 수 있게 적어 둔다 */
export function pids() {
  return children.filter((c) => c.pid && !ended(c) && !c.expected).map((c) => c.pid);
}

function launch(cmd, args, opts) {
  const child = spawn(cmd, args, { stdio: ['ignore', 'pipe', 'pipe'], detached: !win, ...opts });
  children.push(child);
  const log = [];
  for (const s of [child.stdout, child.stderr])
    s.on('data', (d) => {
      log.push(String(d));
      if (log.length > 4000) log.splice(0, 2000); // 오래 띄워 두어도 쌓이지 않게
    });
  child.on('exit', (code) => {
    if (code && !child.expected && !cleaned) console.error(log.slice(-40).join(''));
  });
  return { child, log };
}

/** 백엔드를 port 에 띄우고 대답할 때까지 기다린다. env 에 DB · 사진 폴더 값이 들어 있어야 한다 */
export async function startBackend({ jar, port, env, cwd }) {
  const url = `http://127.0.0.1:${port}`;
  // 자바의 임시 폴더를 이번 실행의 임시 폴더 아래로 — 강제로 끄면 자바가 치우지 못해 tomcat* 폴더가 PC 에 쌓인다
  const javaTmp = path.join(tmp, 'java');
  fs.mkdirSync(javaTmp, { recursive: true });
  const { child, log } = launch('java', [`-Djava.io.tmpdir=${javaTmp}`, '-jar', jar, `--server.port=${port}`, '--server.address=127.0.0.1'], { env, cwd });
  // 포트를 뺏겨 남의 서버가 대답하는 것을 막는다 — 자기 자바가 그 포트로 떴다고 출력한 것을 먼저 본다
  await waitLog(log, new RegExp(`started on port[^\\n]*\\b${port}\\b`, 'i'), '백엔드', child);
  await waitHttp(`${url}/api/auth/me`, '백엔드', child);
  return child;
}

/** vite(dir 의 node_modules)를 port 에 띄운다. args = ['preview', …] 처럼 앞에 붙일 것. 포트를 뺏겨 못 뜨면 strictPort 로 실패한다 */
export async function startFront({ dir, port, backendUrl, env, args = [] }) {
  const baseUrl = `http://127.0.0.1:${port}`;
  const { child, log } = launch(process.execPath, [path.join(dir, 'node_modules', 'vite', 'bin', 'vite.js'), ...args, '--host', '127.0.0.1', '--strictPort'], {
    cwd: dir,
    env: { ...env, E2E_FRONT_PORT: String(port), E2E_BACKEND_URL: backendUrl },
  });
  await waitLog(log, new RegExp(`127\\.0\\.0\\.1:${port}`), '화면 서버', child);
  await waitHttp(`${baseUrl}/api/auth/me`, '화면 서버(백엔드로 이어지는지까지)', child);
  return child;
}
