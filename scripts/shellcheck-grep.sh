#!/usr/bin/env bash
# pipefail 아래 `| grep -q` 의 경쟁(shellcheck SC2337)만 검사한다 — #1260
#
#   bash scripts/shellcheck-grep.sh <파일>…      스크립트를 고쳤으면 고친 파일에만 한 번
#
#   종료 0 문제 없음 · 1 걸린 자리 있음(자리를 출력) · 2 인자 · 3 확인 못 함(shellcheck 가 없거나 실행이 안 됨 — 「문제 없음」이 아니다)
#   shellcheck 찾는 순서: 환경 변수 SHELLCHECK_BIN(시험용 · 지정했는데 없으면 확인 못 함) → PATH → 레포 최상위 tools/shellcheck 아래(작업 폴더에서도 원래 레포 폴더의 tools/)
#   매번 도는 시험(shellcheck 묶음)에는 레포 전체 검사를 넣지 않는다 — 전체는 수 분이 걸린다(#1260).
set -uo pipefail

[ $# -ge 1 ] || { echo "사용: bash scripts/shellcheck-grep.sh <파일>…" >&2; exit 2; }
for f in "$@"; do [ -f "$f" ] || { echo "파일이 없음: $f" >&2; exit 2; }; done

runnable() { [ -n "$1" ] && "$1" --version >/dev/null 2>&1; }
find_sc() {
  if [ -n "${SHELLCHECK_BIN:-}" ]; then runnable "$SHELLCHECK_BIN" && echo "$SHELLCHECK_BIN"; return; fi
  local c root common tools
  c="$(command -v shellcheck 2>/dev/null)" && runnable "$c" && { echo "$c"; return; }
  root="$(git rev-parse --show-toplevel 2>/dev/null)"; tools="$root/tools"
  if [ -n "$root" ] && [ ! -d "$tools" ]; then
    common="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
      && tools="$(cd "$(dirname "$common")" 2>/dev/null && pwd)/tools"
  fi
  for c in "$tools"/shellcheck/win/shellcheck.exe "$tools"/shellcheck/*/shellcheck.exe "$tools"/shellcheck/*/shellcheck; do
    [ -f "$c" ] && runnable "$c" && { echo "$c"; return; }
  done
}

# -i 로 한 규칙만 켜면 shellcheck 가 문법 오류 파일을 조용히 「문제 없음」으로 낸다 — 먼저 문법을 본다
for f in "$@"; do bash -n "$f" 2>/dev/null || { echo "확인 못 함: 문법 오류로 읽지 못함($f) — 「문제 없음」이 아님"; exit 3; }; done

SC="$(find_sc)"
if [ -z "$SC" ]; then
  echo "확인 못 함: shellcheck 를 찾지 못했거나 실행되지 않음 — 「문제 없음」이 아님 (PATH 또는 tools/shellcheck, 환경 변수 SHELLCHECK_BIN)"
  exit 3
fi

out="$("$SC" -i SC2337 -f gcc "$@" 2>&1)"; rc=$?
if [ "$rc" = 0 ]; then echo "shellcheck SC2337: 문제 없음 ($# 개 파일)"; exit 0; fi
other="$(grep -v 'SC2337' <<< "$out")"   # SC2337 줄 말고 다른 줄(읽기 오류 등)이 있으면 판정하지 않는다
if [ "$rc" = 1 ] && [ -z "$other" ] && grep -q 'SC2337' <<< "$out"; then
  printf '%s\n' "$out"; echo "shellcheck SC2337: 걸린 자리 있음 — grep -q 를 here-string(<<<)으로 바꾸거나 -q 를 빼고 >/dev/null 로"
  exit 1
fi
echo "확인 못 함: shellcheck 실행 결과를 읽지 못함(종료 $rc) — 「문제 없음」이 아님"
printf '%s\n' "$out" | head -5
exit 3
