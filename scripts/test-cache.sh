#!/usr/bin/env bash
# 시험 결과 재사용 · 시험 장부 공용 함수 (#1012) — tool-tests.sh · test-scripts.sh 가 source 한다(직접 실행하지 않음).
# 저장 결과는 git 공용 폴더(tool-tests-cache/)에 둔다. 열쇠 = 형식 번호 + 실행 환경(WSL/Git Bash) + 코드 열쇠(scripts 트리 + 시험이 읽는 docs · AGENTS.md · README.md).
# 저장 파일 머리 줄에 주인(사용자 · 레포 origin)을 적고 다르면 쓰지 않는다 — 다른 사용자 · 다른 레포가 만든 저장 자리를 믿지 않음.
# shellcheck shell=bash
# 종류: 안쪽
TC_VER=2
TC_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$TC_HERE/wsl-run.sh" 2>/dev/null || true
tc_hash() { printf '%s' "$*" | git hash-object --stdin; }
tc_env() {   # tc_env <묶음> — 이 묶음이 돌 실행 환경: wsl | gitbash (test-scripts.sh 의 고르기와 같은 규칙 · 엄밀히는 WSL 이 쓰일지 미리 본 것)
  local r="${AX_RUNNER:-}"; [ "${_AX_FROM_RUNNER:-}" = 1 ] || r=""   # 바깥에서 붙인 AX_RUNNER 는 보지 않음 (#1364)
  [ "$r" != wsl ] || { echo wsl; return; }
  if [ -n "$r" ] || [ "${_AX_GITBASH_INNER:-0}" = 1 ] || wsl_windows_only "$1" || ! _wsl_platform; then echo gitbash; return; fi
  if [ -n "$(_wsl_distro 2>/dev/null)" ]; then echo wsl; else echo gitbash; fi
}
tc_owner() { tc_hash "$(whoami 2>/dev/null)|$(git config --get remote.origin.url 2>/dev/null)"; }
tc_tree_key() {   # tc_tree_key <트리 이름> — 그 트리의 scripts 와 docs · AGENTS.md · README.md · .github 틀로 만든 코드 열쇠
  local s d
  s="$(git rev-parse --verify --quiet "$1:scripts")" || return 1
  d="$(git ls-tree "$1" -- docs AGENTS.md README.md .github/ISSUE_TEMPLATE .github/pull_request_template.md | git hash-object --stdin)" || return 1
  tc_hash "$s|$d"
}
tc_work_key() {   # tc_work_key <레포 루트> — 작업 폴더(커밋 안 한 변경 포함)의 코드 열쇠 · 임시 인덱스로 트리를 만들어 읽는다
  local idx t rc
  idx="$(mktemp -u)" || return 1
  t="$( export GIT_INDEX_FILE="$idx"; git -C "$1" read-tree HEAD 2>/dev/null && { git -C "$1" add -A -- scripts docs .github/ISSUE_TEMPLATE; git -C "$1" add -u -- AGENTS.md README.md .github/pull_request_template.md; } >/dev/null 2>&1; git -C "$1" write-tree 2>/dev/null )"; rc=$?
  rm -f "$idx"; [ "$rc" = 0 ] && [ -n "$t" ] || return 1
  tc_tree_key "$t"
}
tc_file() { printf '%s/%s-%s-%s' "$1" "$2" "$(tc_hash "$TC_VER" "$(tc_env "$4")" "$3")" "$4"; }   # tc_file <저장 폴더> <branch|base> <코드 열쇠> <묶음>
# 저장 형식: 머리 줄 · owner <주인> · pass N · fail M · 실패 사례 이름 M 줄 · end. 하나라도 어긋나면 깨진 것으로 보고 쓰지 않는다
tc_read() {   # tc_read <파일> <pass 파일> <fails 파일>  (1 = 없음 · 깨짐 · 주인이 다름 · 실패가 든 것 · TOOL_TESTS_NO_CACHE=1)
  local f="$1" p m
  [ "${TOOL_TESTS_NO_CACHE:-0}" != 1 ] && [ -f "$f" ] || return 1
  [ "$(sed -n 1p "$f")" = "tool-tests-cache $TC_VER" ] && [ "$(tail -n 1 "$f")" = end ] || return 1
  [ "$(sed -n 2p "$f")" = "owner $(tc_owner)" ] || return 1
  p="$(sed -n '3s/^pass \([0-9][0-9]*\)$/\1/p' "$f")"; m="$(sed -n '4s/^fail \([0-9][0-9]*\)$/\1/p' "$f")"
  [ -n "$p" ] && [ -n "$m" ] && [ $((p + m)) -gt 0 ] || return 1
  [ "$m" = 0 ] || return 1   # 통과한 결과만 재사용 — 실패가 든 저장 파일은 쓰지 않음
  [ "$(wc -l < "$f" | tr -d ' ')" = "$((m + 5))" ] || return 1
  printf '%s\n' "$p" > "$2"; awk -v last=$((m + 4)) 'NR >= 5 && NR <= last' "$f" > "$3"
}
tc_write() {   # tc_write <파일> <pass 파일> <fails 파일> — 실패해도 시험 결과에는 영향 없음
  local f="$1" t="$1.$$"
  [ ! -s "$3" ] || return 0   # 실패가 있는 결과는 저장하지 않음
  mkdir -p "$(dirname "$f")" 2>/dev/null || return 0
  { echo "tool-tests-cache $TC_VER"; echo "owner $(tc_owner)"; echo "pass $(cat "$2")"; echo "fail $(grep -c . "$3")"; cat "$3"; echo end; } > "$t" 2>/dev/null && mv -f "$t" "$f" 2>/dev/null
  return 0
}
tc_log_env() {   # tc_log_env <시험 출력 파일> — 실제로 돈 곳: 마지막 「실행:」 줄 · WSL 환경 실패로 바뀐 것은 gitbash-auto (#1364)
  if [[ "$(grep '^실행: ' "$1" | tail -1)" == '실행: WSL'* ]]; then echo wsl; elif grep '^WSL 실행 실패(환경' "$1" >/dev/null; then echo gitbash-auto; else echo gitbash; fi
}
tc_ledger() {   # tc_ledger <부른 곳> <묶음> <초> <통과|실패> <wsl|gitbash|gitbash-auto> <예|아니오> — 시험 장부 한 줄 (gate-log.sh ledger add) · 실패해도 시험 결과는 그대로
  local e="Git Bash"   # (지정) = --gitbash · (자동) = WSL 환경 실패로 바뀜 (#1364)
  case "$5" in wsl) e=WSL ;; gitbash-auto) e="Git Bash(자동)" ;; *) [ "${_AX_GITBASH_INNER:-0}" != 1 ] || e="Git Bash(지정)" ;; esac
  [ -f "$TC_HERE/gate-log.sh" ] && bash "$TC_HERE/gate-log.sh" ledger add "$1" "$2" "$3" "$4" "$e" "$6" || true
}
