// 띄워 보기(app.mjs · #1293)의 산출물 확인 — 해시가 맞아야 띄운다.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

export const JAR = 'board-demo-backend.jar';
export const WEB = 'board-demo-frontend.tar.gz';

/** build.sh 가 만든 SHA256SUMS.txt → 파일 이름별 해시 */
export function sumsFromFile(text) {
  const lines = text.split(/\r?\n/).map((l) => /^([0-9a-f]{64})[ *]+(.+)$/.exec(l));
  return new Map(lines.filter(Boolean).map((m) => [m[2], m[1]]));
}

/** release.sh 가 Release 본문에 쓰는 「  - 이름 · N KB · sha256 <해시>」 줄 — 하나라도 못 읽으면 멈춘다 */
export function sumsFromRelease(body) {
  const want = new Map();
  for (const line of body.split(/\r?\n/)) {
    const m = /^\s*- (\S+) · \d+ KB · sha256 ([0-9a-f]{64})\s*$/.exec(line);
    if (!m) continue;
    if (want.has(m[1]) && want.get(m[1]) !== m[2]) throw new Error(`Release 본문에 ${m[1]} 의 sha256 이 둘이다`);
    want.set(m[1], m[2]);
  }
  for (const f of [JAR, WEB]) if (!want.has(f)) throw new Error(`Release 본문에서 ${f} 의 sha256 줄을 읽지 못했다`);
  return want;
}

/** dir 의 두 파일이 want 와 같은지. from = 해시를 어디서 읽었는지(안내용) */
export function verify(dir, want, from) {
  for (const f of [JAR, WEB]) {
    const got = crypto
      .createHash('sha256')
      .update(fs.readFileSync(path.join(dir, f)))
      .digest('hex');
    if (want.get(f) !== got) throw new Error(`${from} 와 다르다: ${path.join(dir, f)}`);
  }
}
