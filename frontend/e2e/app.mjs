// 앱 띄워 보기 (#1293) — `npm run app -- [이슈 번호 | 태그] [--from <산출물 폴더>] [--shot[=폴더]]` · 끄기 `npm run app -- --stop <이름>`
// 화면 자동 시험과 같은 길(serve.mjs)로 임시 DB · 사진 폴더 · 빈 포트에 띄우고, 자기가 띄운 것만 끈다. 모두 127.0.0.1 에서만 받는다.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { findBrowser } from './browser.mjs';
import { buildJar, childEnv, cleanup, ended, freePort, guard, makeTmp, pids, startBackend, startFront, startPg, stopChild } from './serve.mjs';
import { JAR, sumsFromFile, sumsFromRelease, verify, WEB } from './sums.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const front = path.resolve(here, '..');
const root = path.resolve(front, '..');
const win = process.platform === 'win32';
const PREFIX = 'board-app-';
const TAG = /^(QAS|PROD)-\d{8}-\d{2}$/;
const USAGE = `쓰는 법 (frontend 폴더에서)
  npm run app                               이 폴더의 코드(커밋 전 것 포함)를 띄운다
  npm run app -- <이슈 번호>                그 이슈 작업 폴더의 코드를 띄운다
  npm run app -- <QAS-… | PROD-… 태그>      Release 의 산출물을 받아 띄운다(본문의 sha256 과 맞을 때만)
  npm run app -- --from <산출물 폴더>       빌드해 둔 jar · tar.gz 를 띄운다(SHA256SUMS.txt 가 맞을 때만)
  … --shot[=<폴더>]                         화면 그림(폭 1280 · 390)을 저장하고 끝낸다 (기본 frontend/shots/<이름>/)
  npm run app -- --stop <이름>              그 이름으로 띄운 것을 끈다`;

const t0 = Date.now();
const say = (what) => console.log(`[app ${((Date.now() - t0) / 1000).toFixed(1)}s] ${what}`);
const warn = (what) => console.warn(`[app] 주의: ${what}`);
/** 적은 경로는 명령을 친 폴더 기준 */
const typed = (p) => path.resolve(process.env.INIT_CWD || process.cwd(), p);

function parse(argv) {
  const o = { target: '', from: '', shot: false, shotDir: '', stop: null, help: false };
  for (let i = 0; i < argv.length; i++) {
    const [key, ...rest] = argv[i].split('=');
    const value = rest.join('=');
    const next = () => value || (argv[i + 1] && !argv[i + 1].startsWith('-') ? argv[++i] : '');
    if (key === '-h' || key === '--help') o.help = true;
    else if (key === '--shot') {
      o.shot = true;
      o.shotDir = value;
    } else if (key === '--from') {
      o.from = next();
      if (!o.from) throw new Error('--from 뒤에 산출물 폴더를 적는다');
    } else if (key === '--stop') o.stop = next();
    else if (key.startsWith('-')) throw new Error(`알 수 없는 옵션: ${argv[i]}`);
    else if (!o.target) o.target = argv[i];
    else throw new Error(`인자가 너무 많다: ${argv[i]}`);
  }
  if (o.target && o.from) throw new Error('이슈 번호 · 태그와 --from 은 함께 쓰지 않는다');
  return o;
}

function alive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (e) {
    return e.code === 'EPERM';
  }
}

/** 실행기가 아직 도는가 — 끊긴 실행기의 번호를 다른 프로그램이 다시 쓸 수 있어 node 인지까지 본다. 이름을 못 읽으면 도는 것으로 본다 */
function runnerAlive(pid) {
  if (!alive(pid)) return false;
  const name = path.basename(programName(pid)).toLowerCase();
  return !name || name === path.basename(process.execPath).toLowerCase() || name === 'mainthread'; // Linux 의 node 는 MainThread 로도 보인다
}

/** 그 실행의 임시 DB 프로그램 번호 — 꺼져 있으면 0 */
function pgPid(dir) {
  try {
    return Number(fs.readFileSync(path.join(dir, 'pg', 'postmaster.pid'), 'utf8').split('\n')[0]) || 0;
  } catch {
    return 0;
  }
}

/** 임시 폴더에 적어 둔 실행 목록 — live 는 실행기가 아직 도는 것 */
function runs() {
  const list = [];
  for (const d of fs.readdirSync(os.tmpdir())) {
    if (!d.startsWith(PREFIX)) continue;
    const dir = path.join(os.tmpdir(), d);
    try {
      const info = JSON.parse(fs.readFileSync(path.join(dir, 'run.json'), 'utf8'));
      list.push({ ...info, dir, live: runnerAlive(info.pid) });
    } catch {
      /* 방금 만들었거나 지우는 중 */
    }
  }
  return list;
}

function programName(pid) {
  const r = win ? spawnSync('tasklist', ['/FI', `PID eq ${pid}`, '/FO', 'CSV', '/NH'], { encoding: 'utf8' }) : spawnSync('ps', ['-p', String(pid), '-o', 'comm='], { encoding: 'utf8' });
  const out = (r.stdout || '').trim();
  return win ? (out.startsWith('"') ? out.split('"')[1] : '') : out;
}

/** 강제로 끊긴 실행이 남긴 것 — 보이기만 한다. 끄고 지우는 것은 사람이 한다 */
function reportLeftovers(list) {
  for (const r of list.filter((x) => !x.live)) {
    const left = [...(r.pids || [])];
    left.push(pgPid(r.dir));
    const procs = left.filter((p) => p && alive(p)).map((p) => `${p} ${programName(p)}`.trim());
    warn(`남은 것 「${r.name}」 — 폴더 ${r.dir}${procs.length ? ` · 떠 있을 수 있는 프로그램(번호 이름): ${procs.join(', ')}` : ''}. 확인한 뒤 직접 끄고 지운다(이 명령은 건드리지 않는다).`);
  }
}

async function stop(name) {
  const list = runs();
  const live = list.filter((r) => r.live);
  const hit = live.filter((r) => r.name === name);
  if (hit.length !== 1) {
    console.log(name && !hit.length ? `[app] 「${name}」 로 띄운 것이 없다` : '[app] 끌 이름 하나를 적는다');
    for (const r of live) console.log(`  ${r.name}  ${r.url || '(띄우는 중)'}`);
    if (!live.length) console.log('  (띄운 것 없음)');
    reportLeftovers(list);
    return 1;
  }
  const { dir, pid } = hit[0];
  const db = pgPid(dir); // 폴더가 지워지기 전에 적어 둔다
  fs.writeFileSync(path.join(dir, 'stop'), '');
  const end = Date.now() + 120_000;
  while (runnerAlive(pid)) {
    if (Date.now() > end) {
      console.error(`[app] 2분 안에 꺼지지 않았다: ${name} (실행기 ${pid}) — 빌드 중이면 끝난 뒤에 꺼진다`);
      return 1;
    }
    await new Promise((r) => setTimeout(r, 500));
  }
  // 실행기가 끝난 것만으로는 다 치웠는지 모른다 — 폴더와 DB 를 본다
  const dbLeft = db && alive(db) && /^postgres/i.test(path.basename(programName(db)));
  if (fs.existsSync(dir) || dbLeft) {
    console.error(`[app] 다 치우지 못했다: ${name}${fs.existsSync(dir) ? ` — 남은 폴더 ${dir}` : ''}${dbLeft ? ` · 떠 있는 임시 DB(번호 ${db})` : ''}. 확인한 뒤 직접 끄고 지운다.`);
    return 1;
  }
  console.log(`[app] 껐다: ${name}`);
  return 0;
}

const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40) || 'local';

function git(cwd, ...args) {
  const r = spawnSync('git', ['-C', cwd, ...args], { encoding: 'utf8' });
  return r.status === 0 ? r.stdout.trim() : '';
}

/** 띄우기 전에 볼 수 있는 것은 모두 먼저 본다 — 틀리면 아무것도 만들지 않는다 */
function source(o) {
  if (o.from) {
    const dir = typed(o.from);
    checkArtifacts(dir);
    return { from: dir, name: slug(path.basename(dir)) };
  }
  if (!o.target) {
    const issue = /^issue\/(\d+)-/.exec(git(root, 'branch', '--show-current'));
    return { root, name: issue ? `issue${issue[1]}` : slug(path.basename(root)) };
  }
  if (TAG.test(o.target)) return { tag: o.target, want: sumsFromRelease(gh('release', 'view', o.target, '--json', 'body', '-q', '.body')), name: slug(o.target) };
  const n = /^#?(\d+)$/.exec(o.target)?.[1];
  if (!n) throw new Error(`알 수 없는 대상: ${o.target} — 이슈 번호 · 태그(QAS-YYYYMMDD-NN · PROD-YYYYMMDD-NN)를 적거나 --from 을 쓴다`);
  let dir = '';
  let at = '';
  for (const line of git(root, 'worktree', 'list', '--porcelain').split('\n')) {
    if (line.startsWith('worktree ')) at = line.slice(9);
    else if (line.startsWith(`branch refs/heads/issue/${n}-`)) dir = path.resolve(at);
  }
  if (!dir) throw new Error(`#${n} 의 작업 폴더가 없다 — 빌드 결과가 있으면 --from 을 쓴다`);
  if (!fs.existsSync(path.join(dir, 'frontend', 'node_modules', 'vite', 'bin', 'vite.js'))) throw new Error(`화면 라이브러리가 없다 — 먼저 ${path.join(dir, 'frontend')} 에서 npm ci`);
  // 화면 서버가 백엔드 주소를 바꿔 받지 않는 옛 코드면 8080 의 남의 서버로 이어진다
  if (!fs.readFileSync(path.join(dir, 'frontend', 'vite.config.ts'), 'utf8').includes('E2E_BACKEND_URL')) throw new Error(`#${n} 의 코드는 화면 자동 시험(#1242) 앞의 것이라 띄우지 못한다`);
  return { root: dir, name: `issue${n}` };
}

/** 산출물 둘이 SHA256SUMS.txt 와 같아야 띄운다 */
function checkArtifacts(dir) {
  const sums = path.join(dir, 'SHA256SUMS.txt');
  for (const f of [sums, path.join(dir, JAR), path.join(dir, WEB)]) if (!fs.existsSync(f)) throw new Error(`산출물이 없다: ${f}`);
  verify(dir, sumsFromFile(fs.readFileSync(sums, 'utf8')), 'SHA256SUMS.txt');
}

function gh(...args) {
  const r = spawnSync('gh', args, { cwd: root, encoding: 'utf8' });
  if (r.status !== 0) throw new Error(`gh ${args.slice(0, 3).join(' ')} 실패: ${(r.stderr || r.error?.message || '').trim()}`);
  return r.stdout;
}

/** 그림 폴더는 git 에 올라가지 않는 자리여야 한다 */
function checkShotDir(dir) {
  let at = dir;
  while (!fs.existsSync(at)) {
    if (path.dirname(at) === at) throw new Error(`그림 폴더를 만들 수 없는 자리다(드라이브가 없음): ${dir}`);
    at = path.dirname(at);
  }
  if (git(at, 'rev-parse', '--is-inside-work-tree') !== 'true') return;
  if (spawnSync('git', ['-C', at, 'check-ignore', '-q', path.join(dir, 'a.png')]).status !== 0) throw new Error(`그림 폴더가 git 에 올라갈 수 있는 자리다: ${dir} — 레포 밖이나 frontend/shots/ 아래를 쓴다`);
}

async function start(o) {
  const src = source(o);
  const taken = new Set(runs().filter((r) => r.live).map((r) => r.name));
  let name = src.name;
  for (let i = 2; taken.has(name); i++) name = `${src.name}-${i}`;
  const shotDir = o.shot ? (o.shotDir ? typed(o.shotDir) : path.join(front, 'shots', name)) : '';
  if (shotDir) checkShotDir(shotDir);
  const browser = shotDir ? findBrowser() : '';
  reportLeftovers(runs());

  const tmp = makeTmp(path.join(os.tmpdir(), PREFIX));
  const info = { name, pid: process.pid, url: '', pids: [] };
  const record = () => fs.writeFileSync(path.join(tmp, 'run.json'), JSON.stringify({ ...info, pids: pids() }));
  record();
  // --stop 은 이 파일을 만든다 — 실행기가 스스로 끈다(남이 프로그램을 끄지 않는다)
  setInterval(() => {
    if (!fs.existsSync(path.join(tmp, 'stop'))) return;
    say('끄기 요청을 받음');
    cleanup();
    process.exit(0);
  }, 500);

  const env = childEnv();
  const jar = path.join(tmp, 'app.jar'); // 복사해 띄운다 — 띄워 둔 동안 원래 jar 가 잠기지 않게
  let webDir = '';
  const prebuilt = Boolean(src.from || src.tag);
  if (prebuilt) {
    // 임시 폴더로 가져온 뒤 그 복사본의 해시를 확인한다 — 확인한 것과 띄우는 것이 같게
    const got = path.join(tmp, 'release');
    fs.mkdirSync(got);
    if (src.tag) {
      say(`Release 산출물 받는 중 (${src.tag})`);
      gh('release', 'download', src.tag, '-D', got, '-p', JAR, '-p', WEB);
      verify(got, src.want, 'Release 본문의 sha256');
    } else {
      for (const f of ['SHA256SUMS.txt', JAR, WEB]) fs.copyFileSync(path.join(src.from, f), path.join(got, f));
      checkArtifacts(got);
    }
    say('sha256 확인');
    fs.renameSync(path.join(got, JAR), jar);
    fs.renameSync(path.join(got, WEB), path.join(tmp, WEB));
    fs.mkdirSync(path.join(tmp, 'web'));
    const r = spawnSync('tar', ['-xzf', WEB, '-C', 'web'], { cwd: tmp, encoding: 'utf8' });
    if (r.status !== 0) throw new Error(`화면 묶음을 풀지 못함: ${r.stderr || r.error?.message}`);
    webDir = path.join(tmp, 'web');
  } else {
    say(`백엔드 jar 빌드 (${src.root})`);
    fs.copyFileSync(buildJar(path.join(src.root, 'backend'), env), jar);
  }
  say('백엔드 jar 준비');

  const pg = await startPg(env);
  say('임시 PostgreSQL 뜸');
  const bport = await freePort();
  const fport = await freePort();
  // 옛 판(#1299 앞)은 파일 DB 를 쓴다 — BOARD_DB_PATH 와 작업 폴더를 임시 폴더로 둬 밖에 쓰지 않게 한다
  const beEnv = { ...env, BOARD_DB_URL: pg.url, BOARD_DB_USER: pg.user, BOARD_DB_PATH: path.join(tmp, 'h2', 'board'), BOARD_UPLOAD_PATH: path.join(tmp, 'img'), BOARD_ADMIN_LOGIN_IDS: '' };
  let backend = await startBackend({ jar, port: bport, env: beEnv, cwd: tmp });
  record();
  say(`백엔드 뜸 (${bport})`);

  const api = `http://127.0.0.1:${fport}`;
  const frontend = await startFront({
    dir: prebuilt ? front : path.join(src.root, 'frontend'),
    port: fport,
    backendUrl: `http://127.0.0.1:${bport}`,
    env,
    args: prebuilt ? ['preview', '--outDir', webDir, '--port', String(fport)] : [],
  });
  // 쿠키는 포트로 나뉘지 않는다 — 실행마다 다른 이름의 주소를 써야 로그인이 섞이지 않는다
  info.url = `http://${name}.localhost:${fport}`;
  record();
  say(`화면 서버 뜸 (${fport})`);

  const { makeAccounts, seed, seedNotice } = await import('./seed.mjs');
  const accounts = makeAccounts({ admin: Boolean(shotDir) });
  const accountFile = path.join(tmp, 'accounts.txt');
  fs.writeFileSync(accountFile, `이 실행의 임시 DB 에서만 쓰는 시험 계정 (아이디 비밀번호)\n${Object.values(accounts).map((a) => `${a.loginId} ${a.password}`).join('\n')}\n`, { mode: 0o600 });
  let seeded = null;
  try {
    seeded = await seed(api, accounts, warn);
    say('시험 자료 넣음');
  } catch (e) {
    if (shotDir) throw new Error(`시험 자료를 넣지 못함: ${e.message}`);
    warn(`시험 자료를 넣지 못함: ${e.message}`);
  }

  if (shotDir) {
    // 관리자 목록에 든 아이디는 가입이 안 된다 — 가입한 뒤 목록을 넣고 한 번 다시 띄운다
    await new Promise((r) => setTimeout(r, 1500)); // 옛 판의 파일 DB 는 방금 쓴 것을 조금 뒤에 디스크에 쓴다 — 바로 끄면 글이 사라진다
    stopChild(backend);
    await new Promise((r) => setTimeout(r, 1000)); // 포트가 풀리게
    backend = await startBackend({ jar, port: bport, env: { ...beEnv, BOARD_ADMIN_LOGIN_IDS: accounts.admin.loginId }, cwd: tmp });
    record();
    await seedNotice(api, accounts, warn);
    const { takeShots } = await import('./shots.mjs');
    say('화면 그림 찍는 중');
    const { count, total } = await takeShots({ browserPath: browser, base: info.url, accounts, postId: seeded.postId, dir: shotDir, warn });
    say(`그림 ${count}/${total}장 → ${shotDir}`);
    return count === total ? 0 : 1;
  }

  console.log(`
[app] 떴다: ${info.url}
[app] 시험 계정: ${seeded ? Object.values(accounts).map((a) => a.loginId).join(' · ') : '(없음 — 가입해서 쓴다)'} · 비밀번호는 파일에: ${accountFile}
[app] 끄기: Ctrl+C  또는  npm run app -- --stop ${name}
`);
  return new Promise((resolve) => {
    for (const [what, child] of [['백엔드', backend], ['화면 서버', frontend]]) {
      const gone = () => {
        console.error(`[app] ${what} 이(가) 먼저 끝났다 (종료 코드 ${child.exitCode ?? child.signalCode})`);
        resolve(1);
      };
      if (ended(child)) gone();
      else child.once('exit', gone);
    }
  });
}

let code = 1;
try {
  const o = parse(process.argv.slice(2));
  if (o.help) {
    console.log(USAGE);
    code = 0;
  } else if (o.stop !== null) code = await stop(o.stop);
  else {
    guard({ label: 'app', keep: false });
    code = await start(o);
  }
} catch (e) {
  console.error(`[app] 실패: ${e.message}`);
}
cleanup();
process.exit(code);
