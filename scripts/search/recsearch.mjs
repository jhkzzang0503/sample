#!/usr/bin/env node
// 지난 결정 · 기록 찾기 (#1262) — 이슈 · 댓글의 사본을 이 PC 에 두고 낱말 순위로 찾는다. GitHub 은 읽기만 한다.
//
//   node scripts/search/recsearch.mjs "<말>" ["<바꾼 말>" …]   말마다 위 다섯 건 · 겹친 이슈는 한 번만 (GitHub 을 부르지 않음)
//     --decided = 사람이 정했다 · 안 한다고 적힌 줄(제목에 적혔으면 그 절)과 이슈 본문 「하지 않는 것」 줄에서만 · 어느 쪽이든 지금 지침의 줄을 따로 붙임 (#1409)
//   node scripts/search/recsearch.mjs --update        사본 만들기 · 고치기 (--full 처음부터 다시)
//   옵션: --exclude <번호[,번호]> 그 이슈를 빼고 · --until <YYYY-MM-DD> 그날 전에 쓴 것만
//   사본 자리: 원래 레포 폴더의 tools/recsearch/ (git 에 올리지 않음) · 환경 변수 RECSEARCH_DIR 로 바꿈
// 종료 코드: 0 됨 · 1 못 함(사본 없음 · 깨짐 · GitHub 오류) · 2 쓰는 법이 틀림
// 종류: 일하는 명령
import { execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { FOOTER, StoreError, decidedStore, docStore, expand, loadStore, normalizeRepo, render, renderDocs, saveStore, search, sync } from './lib.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..'); // 지침을 읽는 레포 = 이 스크립트가 있는 곳

const USAGE = `쓰는 법: node scripts/search/recsearch.mjs "<말>" ["<바꾼 말>" …] [--exclude 번호] [--until YYYY-MM-DD] [--decided]  |  --update [--full]
- --decided = 사람이 정했다 · 안 한다고 적힌 줄만 본다 (제안하기 전에)
- 지침 줄은 이 스크립트가 있는 폴더의 것을 읽는다
- 안 나왔다고 정한 적이 없는 것은 아니니 말을 바꿔 다시 찾는다
- 문장보다 짧은 낱말 두세 가지로 바꿔 찾는다 (따옴표 하나 = 말 하나)
- 결과가 없어도 기록이 없다는 뜻은 아니고, 있어도 찾던 기록이 있다는 증명은 아니다
- 뒤에 바뀐 결정이 있을 수 있으니 날짜를 본다`;
const run = (cmd, args) => execFileSync(cmd, args, { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, stdio: ['ignore', 'pipe', 'pipe'] });

export function parseArgs(argv) {
  const o = { help: false, update: false, full: false, decided: false, exclude: [], until: null, words: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '-h' || a === '--help') o.help = true;
    else if (a === '--update') o.update = true;
    else if (a === '--full') o.full = true;
    else if (a === '--decided') o.decided = true;
    else if (a === '--exclude' && argv[i + 1]) o.exclude.push(...argv[++i].split(',').map((n) => Number(n.replace('#', ''))));
    else if (a === '--until' && /^\d{4}-\d\d-\d\d$/.test(argv[i + 1] ?? '')) o.until = argv[++i];
    else if (a.startsWith('--')) return null;
    else o.words.push(a);
  }
  return !o.help && (o.update === (o.words.length > 0) || (o.update && o.decided)) ? null : o;
}

export function storeDir(env = process.env) {
  if (env.RECSEARCH_DIR) return resolve(env.RECSEARCH_DIR);
  const common = run('git', ['rev-parse', '--path-format=absolute', '--git-common-dir']).trim();
  return join(dirname(common), 'tools', 'recsearch');
}

// 지금 레포 — GitHub 을 부르지 않고 이 PC 의 git 설정에서 읽는다 (GH_REPO 를 주면 gh 가 그쪽을 읽으므로 그것)
export function repoId(env = process.env) {
  if (env.GH_REPO) return normalizeRepo(env.GH_REPO);
  try { return normalizeRepo(run('git', ['remote', 'get-url', 'origin'])); } catch { return null; }
}

// 사본이 git 에 올라갈 자리면 만들지 않는다 (다른 레포는 tools/ 를 안 빼 두었을 수 있다)
export function assertIgnored(dir) {
  let at = resolve(dir);
  while (!existsSync(at) && dirname(at) !== at) at = dirname(at); // 아직 없는 폴더는 올라가며 실제로 있는 첫 폴더에서 묻는다
  try { run('git', ['-C', at, 'rev-parse', '--show-toplevel']); } catch { return; } // git 작업 폴더 밖
  try { run('git', ['-C', at, 'check-ignore', '-q', join(relative(at, resolve(dir)), 'records.json')]); }
  catch { throw new Error(`사본 자리가 .gitignore 에 없습니다: ${dir} — git 에 올라갈 수 있어 만들지 않습니다(.gitignore 에 tools/ 를 넣거나 RECSEARCH_DIR 로 레포 밖을 가리키세요)`); }
}

// 저장소 이름은 적지 않는다 — gh 가 {owner} · {repo} 를 지금 레포로 채운다
function github() {
  let calls = 0;
  const api = (args) => { calls++; return JSON.parse(run('gh', ['api', ...args])); };
  const pages = (path) => {
    const all = [];
    for (let page = 1; ; page++) {
      const got = api([`${path}${path.includes('?') ? '&' : '?'}per_page=100&page=${page}`]);
      all.push(...got);
      if (got.length < 100) return all;
    }
  };
  const comment = (c) => ({ id: c.id, n: Number(c.issue_url.split('/').pop()), url: c.html_url, createdAt: c.created_at, updatedAt: c.updated_at, body: c.body ?? '' });
  const query = 'query($owner:String!,$repo:String!,$after:String){repository(owner:$owner,name:$repo){issues(first:100,after:$after,orderBy:{field:CREATED_AT,direction:ASC}){pageInfo{hasNextPage endCursor} nodes{number title state url createdAt updatedAt body comments{totalCount}}}}}';
  return {
    calls: () => calls,
    issues() {
      const all = [];
      for (let after = null; ;) {
        const got = api(['graphql', '-F', 'owner={owner}', '-F', 'repo={repo}', '-f', `query=${query}`, ...(after ? ['-f', `after=${after}`] : [])]).data.repository.issues;
        all.push(...got.nodes.map((i) => ({ ...i, commentCount: i.comments.totalCount })));
        if (!got.pageInfo.hasNextPage) return all;
        after = got.pageInfo.endCursor;
      }
    },
    commentsSince: (since) => pages(`repos/{owner}/{repo}/issues/comments?sort=created&direction=asc${since ? `&since=${since}` : ''}`).map(comment),
    issueComments: (n) => pages(`repos/{owner}/{repo}/issues/${n}/comments`).map(comment),
  };
}

export async function main(argv, { env = process.env, api = null, log = console.log, repo = undefined, root = ROOT } = {}) {
  const o = parseArgs(argv);
  if (!o) { log(USAGE); return 2; }
  if (o.help) { log(USAGE); return 0; }
  const dir = storeDir(env);
  const here = repo === undefined ? repoId(env) : repo;
  let store = null;
  try { store = loadStore(dir); }
  catch (e) {
    if (!(e instanceof StoreError)) throw e;
    if (!o.update) {
      log(`❌ ${e.message}\n   「기록이 없다」는 뜻이 아닙니다 — 찾지 못했습니다. 먼저 node scripts/search/recsearch.mjs --update${e.kind === 'broken' ? ' --full' : ''}`);
      log(`\n${renderDocs(docStore(root), o.words)}\n\n${FOOTER}`); // 사본이 없어도 지침 줄은 보인다
      return 1;
    }
    if (e.kind === 'broken') log(`⚠ ${e.message} — 처음부터 다시 만듭니다`);
  }
  if (!o.update) {
    const from = o.decided ? decidedStore(store) : store;
    const how = o.decided ? { exclude: o.exclude, until: o.until, bare: false } : { exclude: o.exclude, until: o.until };
    const results = o.words.map((query) => ({ query, hits: search(from, o.decided ? expand(query) : query, how) }));
    log(`${render(store, results, here, new Date(), { decided: o.decided })}\n\n${renderDocs(docStore(root), o.words)}\n\n${FOOTER}`);
    return 0;
  }

  assertIgnored(dir);
  const source = api ?? github();
  const t0 = Date.now();
  if (store && !o.full && (!here || store.repo !== here)) log('⚠ 앞의 사본이 이 레포의 것인지 알 수 없어 처음부터 다시 받습니다');
  const { store: next, changes } = await sync(o.full ? null : store, source, here);
  saveStore(dir, next);
  log(`✅ 사본을 ${store && !o.full ? '고쳤습니다' : '만들었습니다'}: 이슈 ${Object.keys(next.issues).length} · 댓글 ${Object.keys(next.comments).length}`);
  log(`   새 것 ${changes.added} · 바뀐 것 ${changes.changed} · 없어진 것 ${changes.removed} · GitHub 조회 ${source.calls?.() ?? '?'}번 · ${((Date.now() - t0) / 1000).toFixed(1)}초`);
  log(`   자리: ${dir}`);
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main(process.argv.slice(2)).then((code) => { process.exitCode = code; }, (e) => {
    console.error(`❌ ${String(e.stderr || e.message).trim().split('\n')[0]}\n   사본은 그대로입니다. 「기록이 없다」는 뜻이 아닙니다.`);
    process.exitCode = 1;
  });
}
