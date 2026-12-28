// 화면 빌드 산출물에 시험 코드 · 시험 도구가 들어가지 않는다 (#1242).
// 빌드는 임시 폴더로 내보내고(레포의 dist 를 건드리지 않음) 모든 파일에서 시험 흔적을 찾는다.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const front = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function* walk(dir) {
  for (const f of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, f.name);
    if (f.isDirectory()) yield* walk(p);
    else yield p;
  }
}

test('npm run build 의 산출물에 시험 코드 · 시험 도구가 없다', () => {
  const out = fs.mkdtempSync(path.join(os.tmpdir(), 'board-e2e-dist-'));
  try {
    const r = spawnSync(process.execPath, [path.join(front, 'node_modules', 'vite', 'bin', 'vite.js'), 'build', '--outDir', out, '--emptyOutDir'], {
      cwd: front,
      encoding: 'utf8',
      env: { ...process.env, E2E_FRONT_PORT: '', E2E_BACKEND_URL: '' },
    });
    assert.equal(r.status, 0, `vite build 실패: ${r.stdout}${r.stderr}`);
    const files = [...walk(out)];
    assert.ok(files.length > 0, '산출물이 비어 있다');
    const bad = [];
    for (const f of files) {
      const text = fs.readFileSync(f, 'latin1');
      for (const needle of ['playwright', 'E2E_BASE_URL', 'E2E_FRONT_PORT', 'E2E_BACKEND_URL', 'board-e2e', 'vitest', '@testing-library', 'testing-library', 'msw/', 'mswjs', 'axe-core', 'jsdom']) if (text.includes(needle)) bad.push(`${path.relative(out, f)} 에 「${needle}」`);
      if (/(^|[\\/])e2e[\\/]/.test(path.relative(out, f))) bad.push(`${path.relative(out, f)} (e2e 폴더)`);
    }
    assert.deepEqual(bad, [], `산출물에 시험 흔적이 있다: ${bad.join(' · ')}`);
    // 시험 파일 · 폴더의 낱말은 스타일에 들어가지 않는다 — src/lib/theme.test.ts · src/test/setup.ts · e2e/theme.test.mjs 의 표시 낱말로 본다 (#1129)
    const css = files.filter((f) => f.endsWith('.css')).map((f) => fs.readFileSync(f, 'utf8'));
    assert.ok(css.length > 0, '스타일 파일이 없다');
    assert.ok(!css.join('').includes('test-canary'), '시험 파일의 낱말이 운영 스타일에 들어갔다');
    // 첫 화면 테마 파일이 들어 있고, 내용이 바뀌면 주소가 바뀌게 ?v= 가 붙는다 (#1129)
    assert.ok(fs.existsSync(path.join(out, 'theme.js')), 'theme.js 가 산출물에 없다');
    assert.match(fs.readFileSync(path.join(out, 'index.html'), 'utf8'), /<script src="\/theme\.js\?v=[0-9a-f]{8}"><\/script>/);
  } finally {
    fs.rmSync(out, { recursive: true, force: true });
  }
});

test('화면 소스에 타입 오류가 없다 — vite build 는 타입을 보지 않는다 (#1286)', () => {
  const r = spawnSync(process.execPath, [path.join(front, 'node_modules', 'typescript', 'bin', 'tsc'), '-b', '--force'], {
    cwd: front,
    encoding: 'utf8',
  });
  assert.equal(r.status, 0, `tsc -b 실패: ${r.stdout}${r.stderr}`);
});

test('화면 소스(src)가 e2e 폴더를 가져오지 않는다', () => {
  // e2e/expect.mjs 처럼 playwright 글자가 없는 파일만 섞여 들어오는 경우는 위 글자 검사로 못 잡는다
  const bad = [];
  for (const f of walk(path.join(front, 'src'))) {
    if (!/\.(tsx?|jsx?|mjs|css)$/.test(f)) continue;
    const text = fs.readFileSync(f, 'utf8');
    if (/(from\s*|import\s*\(?\s*|require\s*\(\s*|@import\s+)['"](?:[^'"]*\/)?e2e(?:\/|['"])/.test(text)) bad.push(path.relative(front, f));
    if (/[\\/]e2e[\\/]/.test(path.relative(path.join(front, 'src'), f))) bad.push(path.relative(front, f));
  }
  assert.deepEqual(bad, [], `src 가 e2e 를 가져온다: ${bad.join(' · ')}`);
});

test('화면 소스(src)의 시험 아닌 파일이 src/test 나 시험 도구를 가져오지 않는다 (#1253)', () => {
  // vitest · msw · testing-library 는 시험 파일(*.test.ts(x))과 src/test/ 안에서만 쓴다 — 화면 코드가 가져오면 산출물에 섞인다
  const tools = /(?:from\s*|import\s*\(?\s*|require\s*\(\s*)['"](?:vitest(?:\/[^'"]*)?|msw(?:\/[^'"]*)?|@testing-library\/[^'"]+|jsdom|(?:@\/|(?:\.{1,2}\/)+)(?:[^'"]*\/)?test(?:\/[^'"]*)?)['"]/;
  const bad = [];
  for (const f of walk(path.join(front, 'src'))) {
    if (!/\.(tsx?|jsx?|mjs)$/.test(f)) continue;
    const rel = path.relative(path.join(front, 'src'), f).replace(/\\/g, '/');
    if (/\.test\.[tj]sx?$/.test(rel) || rel.startsWith('test/')) continue;
    if (tools.test(fs.readFileSync(f, 'utf8'))) bad.push(path.relative(front, f));
  }
  assert.deepEqual(bad, [], `화면 소스가 시험 도구 · src/test 를 가져온다: ${bad.join(' · ')}`);
});
