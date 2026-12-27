#!/usr/bin/env bash
# push 막기 훅 설치 (#645) — 원래 레포 폴더에 pre-push 훅을 건다(이슈 작업 폴더는 start.sh 가 건다).
#
#   bash scripts/install-hooks.sh [폴더]     폴더를 안 주면 이 레포의 원래 레포 폴더
#   막는 것: prod · qa · dev 로 가는 push · force push · 태그 삭제 · 태그 이동 (지침 1장 3 · 4 · 5) — AI 도구와 상관없이
#   푸는 것은 사람만 한다 — README 「push 막기 풀기」
#   사람 PC 전역 git 설정은 건드리지 않는다. 다른 pre-push 훅이 이미 있으면 덮어쓰지 않는다.
# 종료 코드: 0 설치함(이미 설치돼 있어도) · 1 설치하지 못함 · 2 인자 · git 오류
# 종류: PC 차리기
set -uo pipefail
case "${1:-}" in
  -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
esac
[ "$#" -le 1 ] || { echo "ERROR: 인자는 폴더 하나까지 (-h)" >&2; exit 2; }
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/gh-lib.sh" >/dev/null 2>&1 || { echo "ERROR: gh-lib.sh 를 읽지 못했습니다" >&2; exit 2; }
if [ -n "${1:-}" ]; then DIR="$1"
else
  COMMON="$(git -C "$HERE" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || { echo "ERROR: git 레포 안에서 실행하세요" >&2; exit 2; }
  DIR="$(cd "$(dirname "$COMMON")" && pwd)"
fi
git -C "$DIR" rev-parse --git-dir >/dev/null 2>&1 || { echo "ERROR: git 레포가 아닙니다: $DIR" >&2; exit 2; }
gh_install_prepush_hook "$DIR"; rc=$?
case "$rc" in
  0) echo "push 막기 훅 설치: $(gh_prepush_hook_dir "$DIR")/pre-push" ;;
  2) echo "ERROR: 다른 pre-push 훅이 이미 있어 덮어쓰지 않았습니다: $(gh_prepush_hook_dir "$DIR")/pre-push — 사람이 확인하세요" >&2; exit 1 ;;
  *) echo "ERROR: push 막기 훅을 설치하지 못했습니다: $DIR" >&2; exit 1 ;;
esac
