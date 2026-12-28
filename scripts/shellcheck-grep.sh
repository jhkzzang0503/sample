#!/usr/bin/env bash
# pipefail 아래 `| grep -q` 의 경쟁(shellcheck SC2337)만 검사한다 — #1260
#
#   bash scripts/shellcheck-grep.sh <파일>…      스크립트를 고쳤으면 고친 파일에만 한 번
#
#   종료 0 문제 없음 · 1 걸린 자리 있음(자리를 출력) · 2 인자 · 3 확인 못 함(shellcheck 가 없거나 실행이 안 됨 · 이 규칙을 모르는 옛 판 · 문법 오류 — 「문제 없음」이 아니다)
#   shellcheck 찾는 순서: 환경 변수 SHELLCHECK_BIN(시험용 · 지정했는데 없으면 확인 못 함) → PATH → 레포 최상위 tools/shellcheck 아래
#     (작업 폴더 · WSL · 레포 밖에 풀어 돌리는 시험에서도 원래 레포 폴더의 tools/ 를 찾음 — TOOL_TESTS_TOOLS_DIR 는 tool-tests.sh 가 정함)
#   매번 검사 전에 일부러 틀린 짧은 샘플을 같은 실행에 넣어 SC2337 이 나오는지 본다 — 안 나오면(옛 shellcheck) 확인 못 함.
#   모든 파일에 pipefail 설정 한 줄을 첫 명령 앞에 붙여 검사하고 줄 번호는 원래대로 맞춘다(다른 스크립트가 읽어 들이는 파일도 같은 모양으로 검사).
#   매번 도는 시험(shellcheck 묶음)에는 레포 전체 검사를 넣지 않는다 — 전체는 수 분이 걸린다(#1260).
# 종류: 검사
set -uo pipefail

[ $# -ge 1 ] || { echo "사용: bash scripts/shellcheck-grep.sh <파일>…" >&2; exit 2; }
for f in "$@"; do [ -f "$f" ] || { echo "파일이 없음: $f" >&2; exit 2; }; done

runnable() { [ -n "$1" ] && "$1" --version >/dev/null 2>&1; }
to_unix() {   # Windows 경로(C:/…)면 WSL 경로로 — 그 밖은 그대로
  case "$1" in
    [A-Za-z]:*) command -v wslpath >/dev/null 2>&1 && wslpath -u "$1" 2>/dev/null || printf '%s' "$1" ;;
    *) printf '%s' "$1" ;;
  esac
}
tools_dirs() {   # 원래 레포 폴더의 tools/ 후보 — 한 줄에 하나
  local root common gf gd
  [ -z "${TOOL_TESTS_TOOLS_DIR:-}" ] || to_unix "$TOOL_TESTS_TOOLS_DIR"; echo
  root="$(git rev-parse --show-toplevel 2>/dev/null)"
  if [ -n "$root" ]; then
    echo "$root/tools"
    common="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && echo "$(cd "$(dirname "$common")" 2>/dev/null && pwd)/tools"
  fi
  # git 이 작업 폴더를 못 읽는 곳(WSL) — 작업 폴더의 .git 파일(gitdir: <원래 .git>/worktrees/<이름>)에서 원래 레포 폴더를 찾는다
  gf="$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)/.git"
  if [ -f "$gf" ]; then
    gd="$(sed -n 's/^gitdir: *//p' "$gf" | head -1 | tr -d '\r')"; gd="$(to_unix "$gd")"
    [ -z "$gd" ] || echo "$(dirname "${gd%/worktrees/*}")/tools"
  fi
}
find_sc() {
  if [ -n "${SHELLCHECK_BIN:-}" ]; then runnable "$SHELLCHECK_BIN" && echo "$SHELLCHECK_BIN"; return; fi
  local c t
  c="$(command -v shellcheck 2>/dev/null)" && runnable "$c" && { echo "$c"; return; }
  local linux_first=0; grep -qi microsoft /proc/version 2>/dev/null && linux_first=1
  while IFS= read -r t; do
    [ -d "$t/shellcheck" ] || continue
    if [ "$linux_first" = 1 ]; then set -- "$t"/shellcheck/*/shellcheck "$t"/shellcheck/win/shellcheck.exe "$t"/shellcheck/*/shellcheck.exe
    else set -- "$t"/shellcheck/win/shellcheck.exe "$t"/shellcheck/*/shellcheck.exe "$t"/shellcheck/*/shellcheck; fi
    for c in "$@"; do [ -f "$c" ] && runnable "$c" && { echo "$c"; return; }; done
  done < <(tools_dirs | awk 'NF && !seen[$0]++')
}

# -i 로 한 규칙만 켜면 shellcheck 가 문법 오류 파일을 조용히 「문제 없음」으로 낸다 — 먼저 문법을 본다
for f in "$@"; do bash -n "$f" 2>/dev/null || { echo "확인 못 함: 문법 오류로 읽지 못함($f) — 「문제 없음」이 아님"; exit 3; }; done

SC="$(find_sc)"
if [ -z "$SC" ]; then
  echo "확인 못 함: shellcheck 를 찾지 못했거나 실행되지 않음 — 「문제 없음」이 아님 (PATH 또는 tools/shellcheck, 환경 변수 SHELLCHECK_BIN)"
  exit 3
fi

# 검사할 사본 — 이름은 f<번호>-<파일 이름>(경로 변환 없이 줄 번호만 맞추려고) · 모든 파일의 첫 명령 앞에 pipefail 한 줄을 붙이고(이미 켠 파일도 똑같이 — 글자로 가리지 않음) 그 줄 번호를 기록
tmp="$(mktemp -d)" || { echo "확인 못 함: 임시 폴더를 만들지 못함 — 「문제 없음」이 아님"; exit 3; }
trap 'rm -rf "$tmp"' EXIT
map="$tmp/map.tsv"; : > "$map"; i=0
for f in "$@"; do
  i=$((i+1)); c="f$i-$(basename "$f")"
  ins="$(awk '!/^[[:space:]]*(#|$)/ { print NR; exit }' "$f")"; [ -n "$ins" ] || ins=$(( $(wc -l < "$f") + 1 ))
  awk -v n="$ins" 'NR == n { print "set -o pipefail" } { print } END { if (NR < n) print "set -o pipefail" }' "$f" > "$tmp/$c"
  printf '%s\t%s\t%s\n' "$c" "$f" "$ins" >> "$map"
done
printf '#!/usr/bin/env bash\nset -uo pipefail\nif git log | grep -q foo; then echo y; fi\n' > "$tmp/sanity.sh"

out="$(cd "$tmp" && "$SC" -i SC2337 -f gcc sanity.sh f*-* 2>&1)"; rc=$?
# 샘플 때문에 정상 종료 값은 늘 1 이다 — 1 이 아니면(중간에 죽음 · 137 등) 읽은 결과가 온전하지 않으니 문제 없음으로 읽지 않는다
if [ "$rc" != 1 ]; then echo "확인 못 함: shellcheck 가 정상으로 끝나지 않음(종료 $rc) — 「문제 없음」이 아님"; exit 3; fi
# 일부러 틀린 샘플에서 SC2337 이 안 나오면 이 shellcheck 는 이 규칙을 모른다(또는 규칙이 꺼져 있다) — 아무것도 못 찾은 것을 「문제 없음」으로 읽지 않는다
if ! grep -q '^sanity\.sh:.*SC2337' <<< "$out"; then
  echo "확인 못 함: 이 shellcheck 는 SC2337 을 모르거나 켜지 못함(옛 판?) — 「문제 없음」이 아님 (경로: $SC)"
  exit 3
fi
rest="$(grep -v '^sanity\.sh:' <<< "$out")"
# 사본 이름 · 줄 번호를 원래대로
rest="$(awk -F'\t' 'NR == FNR { orig[$1] = $2; ins[$1] = $3; next }
  { n = index($0, ":"); name = substr($0, 1, n - 1)
    if (name in orig) { r = substr($0, n + 1); m = index(r, ":"); ln = substr(r, 1, m - 1) + 0; if (ins[name] > 0 && ln > ins[name]) ln--; print orig[name] ":" ln substr(r, m) } else print }' "$map" - <<< "$rest")"
if [ -z "$rest" ]; then echo "shellcheck SC2337: 문제 없음 ($# 개 파일)"; exit 0; fi
other="$(grep -v 'SC2337' <<< "$rest")"   # SC2337 줄 말고 다른 줄(읽기 오류 등)이 있으면 판정하지 않는다
if [ -z "$other" ]; then
  printf '%s\n' "$rest"; echo "shellcheck SC2337: 걸린 자리 있음 — grep -q 를 here-string(<<<)으로 바꾸거나 -q 를 빼고 >/dev/null 로"
  exit 1
fi
echo "확인 못 함: shellcheck 실행 결과를 읽지 못함(종료 $rc) — 「문제 없음」이 아님"
printf '%s\n' "$other" | head -5
exit 3
