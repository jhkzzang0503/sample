// 화면 자동 시험용 임시 PostgreSQL (#1299) — 설치 없이 풀어 둔 tools/pgsql 을 scripts/pg-local.sh 로 임시 자료 폴더 · 빈 포트에 띄우고 끈다.
// 띄우고 끄는 일은 이 파일에만 둔다(run.mjs 는 부르기만). 자기가 띄운 것만 끈다 — 자료 폴더로 가린다. 개발 DB(backend/data/pg)에는 닿지 않는다.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const script = path.resolve(here, '..', '..', 'scripts', 'pg-local.sh');
const USER = 'board';
const DB = 'board';

/** Git Bash 의 bash — Windows 에서 그냥 `bash` 는 WSL 로 잡힐 수 있다(README 「Windows 에서 실행」). E2E_BASH 로 바꿀 수 있다 */
function findBash() {
  if (process.env.E2E_BASH) return process.env.E2E_BASH;
  if (process.platform !== 'win32') return 'bash';
  const roots = [process.env.ProgramFiles, process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, 'Programs')].filter(Boolean);
  for (const r of roots) {
    const p = path.join(r, 'Git', 'bin', 'bash.exe');
    if (fs.existsSync(p)) return p;
  }
  throw new Error('Git Bash 를 찾지 못했다 — Git for Windows 를 설치하거나 E2E_BASH 에 bash 실행 파일 경로를 적는다');
}

/**
 * 임시 PostgreSQL 을 띄운다. dir = 자료 폴더(없는 폴더 · 임시 폴더 아래) · port = 빈 포트 · env = 자식에게 줄 환경(개발자의 BOARD_* 는 빠져 있다).
 * 돌려주는 것: 접속 주소 · 계정 · stop()(여러 번 불러도 되고 실패해도 던지지 않는다).
 */
export function startTempPg({ dir, port, env }) {
  const bash = findBash();
  const data = dir.replace(/\\/g, '/');
  // 실행 파일 폴더를 따로 정해 둔 PC(BOARD_PG_HOME)는 그대로 따른다 — 나머지 BOARD_* 는 넘기지 않는다
  const childEnv = { ...env };
  if (process.env.BOARD_PG_HOME) childEnv.BOARD_PG_HOME = process.env.BOARD_PG_HOME;
  const call = (cmd) => spawnSync(bash, [script, cmd, '--data', data, '--port', String(port)], { env: childEnv, encoding: 'utf8' });
  let started = false;
  const stop = () => {
    if (!started) return;
    started = false;
    try {
      call('stop');
    } catch {
      /* 이미 꺼짐 */
    }
  };
  for (const cmd of ['init', 'start']) {
    if (cmd === 'start') started = true; // 띄우다 실패해도 끄기를 시도한다
    const r = call(cmd);
    if (r.status !== 0) {
      stop();
      throw new Error(`임시 PostgreSQL ${cmd} 실패 (종료 코드 ${r.status})\n${r.stdout || ''}${r.stderr || ''}${r.error ? r.error.message : ''}`);
    }
  }
  return { url: `jdbc:postgresql://127.0.0.1:${port}/${DB}`, user: USER, stop };
}
