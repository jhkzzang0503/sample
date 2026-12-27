# 시험 묶음 shellcheck — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh shellcheck 로
# shellcheck shell=bash
# 묶음순서: 128
# 설명: shellcheck-grep.sh — pipefail 아래 `| grep -q` 경쟁(SC2337)만 검사 · 일부러 넣은 실수는 걸림 · shellcheck 가 없거나 실행이 안 되면 「확인 못 함」(#1260)
# ============================================================ shellcheck — shellcheck-grep.sh (#1260)
t_shellcheck() {
  echo "[shellcheck] SC2337 만 검사 — 걸림 · 문제 없음 · 확인 못 함은 통과로 읽히지 않음"
  local d="$W/shc" g; mkdir -p "$d"; g="$HERE/shellcheck-grep.sh"
  # 짧은 샘플만(레포 전체 검사는 수 분이라 넣지 않음)
  printf '#!/usr/bin/env bash\nset -uo pipefail\nif git log | grep -q foo; then echo y; fi\n' > "$d/bad.sh"
  printf '#!/usr/bin/env bash\nset -uo pipefail\nlog="$(git log)"\nif grep -q foo <<< "$log"; then echo y; fi\n' > "$d/good.sh"
  printf '#!/usr/bin/env bash\nif git log | grep -q foo; then echo y; fi\n' > "$d/nopipefail.sh"
  printf '#!/usr/bin/env bash\nif [ then\n' > "$d/broken.sh"
  check "인자 없음 → 사용법" 2 "사용:" "" -- bash "$g"
  check "없는 파일 → 거부" 2 "파일이 없음" "" -- bash "$g" "$d/없음.sh"
  # 확인 못 함 — shellcheck 가 없거나 실행이 안 되면 「문제 없음」이 아니다 (shellcheck 설치와 상관없이 도는 사례)
  check "shellcheck 를 못 찾으면 확인 못 함 · 종료 3" 3 "확인 못 함" "SC2337: 문제 없음" -- env SHELLCHECK_BIN="$d/없는-실행파일" bash "$g" "$d/good.sh"
  printf '#!/bin/sh\nexit 2\n' > "$d/fake-sc"; chmod +x "$d/fake-sc"
  check "실행이 안 되면(--version 실패) 확인 못 함 · 종료 3" 3 "확인 못 함" "SC2337: 문제 없음" -- env SHELLCHECK_BIN="$d/fake-sc" bash "$g" "$d/good.sh"
  printf '#!/bin/sh\n[ "$1" != --version ] || exit 0\necho "알 수 없는 출력"; exit 1\n' > "$d/odd-sc"; chmod +x "$d/odd-sc"
  check "결과를 읽지 못하면 확인 못 함 · 종료 3" 3 "확인 못 함" "SC2337: 문제 없음" -- env SHELLCHECK_BIN="$d/odd-sc" bash "$g" "$d/good.sh"
  printf '#!/bin/sh\nexit 0\n' > "$d/always0-sc"; chmod +x "$d/always0-sc"
  check "항상 0 으로 끝나는 가짜(이 규칙을 모르는 옛 shellcheck)는 확인 못 함 · 종료 3" 3 "확인 못 함" "SC2337: 문제 없음" -- env SHELLCHECK_BIN="$d/always0-sc" bash "$g" "$d/bad.sh"
  printf '#!/bin/sh\n[ "$1" != --version ] || exit 0\necho "sanity.sh:3:14: warning: fake [SC2337]"; exit 137\n' > "$d/killed-sc"; chmod +x "$d/killed-sc"
  check "샘플 결과만 내고 죽으면(137) 확인 못 함 · 종료 3" 3 "확인 못 함" "SC2337: 문제 없음" -- env SHELLCHECK_BIN="$d/killed-sc" bash "$g" "$d/good.sh"
  check "문법 오류 파일은 문제 없음으로 읽지 않음 · 종료 3" 3 "확인 못 함" "SC2337: 문제 없음" -- bash "$g" "$d/broken.sh"
  # 실제 shellcheck 가 필요한 사례 — 이 PC 에서 못 찾으면 통과로 세지 않고 「확인 못 함 n」으로 알린다
  OUT="$(bash "$g" "$d/good.sh" 2>&1)"; local rc=$?
  if [ "$rc" = 3 ] && grep -qF "찾지 못했거나" <<< "$OUT"; then   # 못 찾은 경우만 건너뜀 — 그 밖의 3(옛 판 · 죽음 · 읽기 실패)은 아래 사례가 실패로 센다
    echo "  ⚠ 확인 못 함 3 — 이 PC 에서 shellcheck 를 못 찾아 실제 shellcheck 사례 3건을 돌리지 못함(통과로 세지 않음)"
  else
    check "고친 모양(here-string)은 문제 없음 · 종료 0" 0 "문제 없음" "" -- bash "$g" "$d/good.sh"
    check "일부러 넣은 실수(| grep -q + pipefail)는 걸림 · 종료 1" 1 "bad.sh:3:" "" -- bash "$g" "$d/bad.sh"
    check "pipefail 설정이 없는 파일도 설정을 붙여 검사 · 걸림 · 줄 번호는 원래대로" 1 "nopipefail.sh:2:" "" -- bash "$g" "$d/nopipefail.sh"
  fi
}

bundle_shellcheck() { t_shellcheck; }
