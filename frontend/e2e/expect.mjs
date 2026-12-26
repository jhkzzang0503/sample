// playwright-core 에는 expect 가 없다 — 이 시험에 필요한 두 가지만 기다리며 확인한다(별도 시험 도구를 더하지 않는다).
// 같은 글이 여러 곳에 보여도 하나라도 보이면 통과(.first())한다.
async function waitFor(fn, what, ms = 15_000) {
  const end = Date.now() + ms;
  let last = '';
  while (Date.now() < end) {
    try {
      if (await fn()) return;
    } catch (e) {
      last = String(e.message).split('\n')[0];
    }
    await new Promise((r) => setTimeout(r, 150));
  }
  throw new Error(`${what} ${ms / 1000}초 안에 되지 않았다${last ? ` (${last})` : ''}`);
}

export function expect(locator) {
  const l = locator.first();
  const d = String(locator);
  return {
    toBeVisible: () => waitFor(() => l.isVisible(), `보여야 한다: ${d} —`),
    toHaveAttribute: (name, value) => waitFor(async () => (await l.getAttribute(name)) === value, `${d} 의 ${name} 이(가) ${value} 여야 한다 —`),
  };
}
