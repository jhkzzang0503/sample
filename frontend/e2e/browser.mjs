// PC 에 설치된 Edge · Chrome 을 찾는다 — 내려받지 않는다. 없으면 무엇이 필요한지 말하고 실패한다(건너뛰고 통과하지 않음).
// E2E_BROWSER_PATH 로 직접 지정할 수 있다.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

export function findBrowser() {
  const given = process.env.E2E_BROWSER_PATH;
  if (given) {
    if (!fs.existsSync(given)) throw new Error(`E2E_BROWSER_PATH 의 파일이 없다: ${given}`);
    return given;
  }
  const pf = [process.env.ProgramFiles, process.env['ProgramFiles(x86)'], process.env.LOCALAPPDATA].filter(Boolean);
  const cands = [];
  if (process.platform === 'win32') {
    for (const r of pf) {
      cands.push(path.join(r, 'Microsoft', 'Edge', 'Application', 'msedge.exe'));
      cands.push(path.join(r, 'Google', 'Chrome', 'Application', 'chrome.exe'));
    }
  } else if (process.platform === 'darwin') {
    cands.push('/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome');
  } else {
    for (const n of ['microsoft-edge', 'google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser']) {
      const r = spawnSync('which', [n], { encoding: 'utf8' });
      if (r.status === 0 && r.stdout.trim()) cands.push(r.stdout.trim());
    }
  }
  const hit = cands.find((p) => fs.existsSync(p));
  if (!hit) {
    throw new Error('Edge 또는 Chrome 을 찾지 못했다. 설치하거나 E2E_BROWSER_PATH 에 실행 파일 경로를 적어 다시 실행한다 (브라우저는 내려받지 않는다).');
  }
  return hit;
}
