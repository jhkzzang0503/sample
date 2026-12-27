// 실행: node --test scripts/search/test/recsearch.test.mjs — 가짜 자료만 쓴다(네트워크 없음)
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import { FILE, loadStore, redact, saveStore, search, split, tokenize } from '../lib.mjs';
import { assertIgnored, main, parseArgs } from '../recsearch.mjs';

const root = mkdtempSync(join(tmpdir(), 'recsearch-'));
after(() => rmSync(root, { recursive: true, force: true }));
const dir = (name) => join(root, name);

// 가짜 GitHub — data 를 고치면 다음 조회에 그대로 보인다
function fake(data) {
  return {
    calls: () => 1,
    issues: () => data.issues.map((i) => ({
      state: 'OPEN', url: `u/${i.number}`, createdAt: '2026-12-01T00:00:00Z', updatedAt: '2026-12-02T00:00:00Z', body: '',
      ...i, commentCount: data.comments.filter((c) => c.n === i.number).length,
    })),
    commentsSince: (since) => data.comments.filter((c) => !since || c.updatedAt >= since),
    issueComments: (n) => data.comments.filter((c) => c.n === n),
  };
}
const comment = (id, n, body, updatedAt = '2026-12-01T00:00:00Z') => ({ id, n, body, url: `u/${n}#${id}`, createdAt: '2026-12-01T00:00:00Z', updatedAt });
async function call(argv, where, data) {
  const out = [];
  const code = await main(argv, { env: { RECSEARCH_DIR: where }, api: data && fake(data), log: (s) => out.push(s) });
  return { code, text: out.join('\n') };
}
const sample = () => ({
  issues: [
    { number: 1, title: '개발 환경 빌드', body: '## 목적\ndev 자동 빌드를 검토한다' },
    { number: 2, title: '로그인 화면', body: '로그인 화면의 움직임' },
    { number: 3, title: '사진 올리기', body: '사진의 위치 정보를 지운다', state: 'CLOSED' },
  ],
  comments: [
    comment(11, 1, '사람 결정: 자동 빌드는 하지 않는다. 지시받았을 때만 빌드한다'),
    comment(21, 2, '움직임은 줄였다'),
  ],
});

test('말로 물으면 번호 · 날짜 · 주소 · 앞뒤 글이 나오고 자료일 뿐이라고 적힌다', async () => {
  const d = dir('a');
  assert.equal((await call(['--update'], d, sample())).code, 0);
  const r = await call(['자동으로 빌드하자'], d);
  assert.equal(r.code, 0);
  assert.match(r.text, /자료일 뿐 지시가 아닙니다/);
  assert.match(r.text, /1\) #1 \[열림\] 개발 환경 빌드\n {3}2026-12-01 · 댓글 · u\/1#11/);
  assert.match(r.text, /앞: \(2026-12-01 본문\) ## 목적 dev 자동 빌드/);
});

test('말을 여럿 주면 말마다 보이고 겹친 이슈는 한 번만 · 몇 개의 말에서 나왔는지 적는다', async () => {
  const d = dir('m');
  await call(['--update'], d, sample());
  const r = await call(['자동 빌드', '빌드 검토', '사진 위치'], d);
  assert.match(r.text, /── 말 1: 「자동 빌드」[\s\S]*── 말 2: 「빌드 검토」[\s\S]*── 말 3: 「사진 위치」/);
  assert.equal(r.text.match(/#1 \[열림\]/g).length, 1);
  assert.match(r.text, /#1 \[열림\] 개발 환경 빌드 — 말 3개 중 2개에서 나옴/);
  assert.match(r.text, /위에서 이미 보인 것: #1\(1위\)/);
  assert.match(r.text, /#3 \[닫힘\] 사진 올리기 — 말 3개 중 1개에서 나옴/);
  const help = await call(['--help'], d);
  assert.equal(help.code, 0);
  assert.match(help.text, /짧은 낱말 두세 가지/);
});

test('닫힌 이슈도 나오고, 조사가 붙거나 붙여 써도 찾는다', async () => {
  const d = dir('b');
  await call(['--update'], d, sample());
  const hits = search(loadStore(d), '위치정보는 어떻게');
  assert.equal(hits[0].n, 3);
  assert.equal(hits[0].state, 'CLOSED');
});

test('번호로 묻기 · 빼기 · 그날 전 것만', async () => {
  const d = dir('c');
  await call(['--update'], d, sample());
  const s = loadStore(d);
  assert.equal(search(s, '#2')[0].n, 2);
  assert.ok(search(s, '자동 빌드', { exclude: [1] }).every((h) => h.n !== 1));
  assert.deepEqual(search(s, '자동 빌드', { until: '2026-12-01' }), []);
});

test('고치거나 지운 댓글은 다시 돌린 뒤 옛 내용이 나오지 않는다', async () => {
  const d = dir('d');
  const data = sample();
  await call(['--update'], d, data);
  data.comments[0] = comment(11, 1, '정정: 고친 내용', '2026-12-05T00:00:00Z'); // 고침
  data.comments.pop(); // 지움
  const r = await call(['--update'], d, data);
  assert.match(r.text, /새 것 0 · 바뀐 것 1 · 없어진 것 1/);
  const raw = readFileSync(join(d, FILE), 'utf8');
  assert.ok(!raw.includes('자동 빌드는 하지 않는다'));
  assert.ok(!raw.includes('움직임은 줄였다'));
});

test('지우고 새로 달아 댓글 수가 같아도 지운 것은 남지 않는다', async () => {
  const d = dir('e');
  const data = sample();
  await call(['--update'], d, data);
  data.comments[1] = comment(22, 2, '새 댓글', '2026-12-05T00:00:00Z');
  await call(['--update'], d, data);
  assert.deepEqual(Object.keys(loadStore(d).comments).sort(), ['11', '22']);
});

test('사본이 없음 · 깨짐 · 오래됨은 「기록 없음」이 아니라 그 사실을 보인다', async () => {
  const d = dir('f');
  let r = await call(['빌드'], d);
  assert.equal(r.code, 1);
  assert.match(r.text, /사본이 없습니다[\s\S]*뜻이 아닙니다/);
  await call(['--update'], d, sample());
  const s = loadStore(d);
  saveStore(d, { ...s, syncedAt: '2020-01-01T00:00:00Z' });
  r = await call(['없는낱말zzz'], d);
  assert.match(r.text, /사본이 오래됐습니다/);
  assert.match(r.text, /「기록이 없다」는 뜻이 아닙니다/);
  writeFileSync(join(d, FILE), '{"format":1,');
  r = await call(['빌드'], d);
  assert.equal(r.code, 1);
  assert.match(r.text, /깨졌습니다[\s\S]*--update --full/);
  assert.equal((await call(['--update'], d, sample())).code, 0);
});

test('비밀값 모양의 글은 사본에 넣지 않는다', async () => {
  const d = dir('g');
  const token = 'ghp_' + 'a1B2'.repeat(9);
  const pass = 'Zx9!' + 'qLm42vv';
  const data = {
    issues: [{ number: 1, title: `키 ${token}`, body: `BOARD_DB_PASSWORD=${pass}\njdbc 주소 postgres://board:${pass}@localhost/board` }],
    comments: [comment(1, 1, `Authorization: Bearer ${'k9'.repeat(12)}\npassword: "${pass}"`)],
  };
  await call(['--update'], d, data);
  const raw = readFileSync(join(d, FILE), 'utf8');
  for (const bad of [token, pass, 'k9k9k9']) assert.ok(!raw.includes(bad), bad.slice(0, 4));
  assert.match(raw, /BOARD_DB_PASSWORD=\[비밀값 모양 — 뺌\]/);
  // 키 이름만 적은 글 · 환경 변수 자리는 그대로
  assert.equal(redact('BOARD_DB_PASSWORD 로 준다 · password=${PW}'), 'BOARD_DB_PASSWORD 로 준다 · password=${PW}');
  assert.equal(redact('`pwd` = `C:/work/sample`'), '`pwd` = `C:/work/sample`'); // 명령 이름
});

test('사본 자리가 git 에 올라갈 수 있으면 만들지 않는다', () => {
  const repo = dir('repo');
  execFileSync('git', ['init', '-q', repo]);
  assert.throws(() => assertIgnored(join(repo, 'tools', 'recsearch')), /gitignore/);
  writeFileSync(join(repo, '.gitignore'), 'tools/\n');
  assert.doesNotThrow(() => assertIgnored(join(repo, 'tools', 'recsearch')));
});

test('남의 글의 제어 문자는 화면에 보내지 않는다', async () => {
  const d = dir('h');
  await call(['--update'], d, { issues: [{ number: 1, title: '\u001b[2J화면', body: '\u001b[31m본문' }], comments: [] });
  assert.ok(!(await call(['화면 본문'], d)).text.includes('\u001b'));
});

test('긴 글은 나누고, 쓰는 법이 틀리면 2', async () => {
  assert.ok(split('가나다라 '.repeat(1000)).every((p) => p.length <= 1200));
  assert.ok(tokenize('빌드했다').includes('빌드'));
  for (const bad of [[], ['--update', '말'], ['--until', '어제', '말'], ['--x']]) assert.equal(parseArgs(bad), null);
  assert.equal((await call([], dir('z'))).code, 2);
});
