#!/usr/bin/env bash
# 새 PC 점검 (#471) — 작업 전에 빠진 것만 출력한다. 설치 · 로그인 · 설정은 사람이 한다(아무것도 설치하지 않음).
#
#   bash scripts/pc-check.sh
#   보는 것: gh(설치 · 로그인) · git 사용자 · push 막기 훅(원래 레포 폴더) · 도구 설정의 명령 직전 훅 연결 · 금지 설정(#680) · 작업 폴더 자리 · JDK 21 · Node 22 (tools/ 또는 PC 설치) · WSL(선택 · 「참고」) · 빌드 캐시(Gradle · npm)
#   도구 설정 파일 자리는 레포에 박지 않는다 — <작업 폴더 자리>/local.env 의 HOOK_CONFIG_FILE · DENY_CONFIG_FILE(경로) 로 받고, 키 · 파일이 없으면 「참고: 확인 못 함」(빠진 것으로 세지 않음).
#   빠진 것이 없으면 「빠진 것 없음」 한 줄. WSL 점검 저장 파일이 없으면 wsl-run.sh 가 한 번 점검해 저장한다.
# 종료 코드: 0 빠진 것 없음(「참고」만 있어도) · 1 빠진 것 있음 · 2 실행 오류
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요" >&2; exit 2
fi
case "${1:-}" in
  "") ;;
  -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "ERROR: 알 수 없는 인자: $1 (-h)" >&2; exit 2 ;;
esac
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || { echo "ERROR: git 레포 안에서 실행하세요" >&2; exit 2; }
MAIN="$(cd "$(dirname "$COMMON")" && pwd)"
MISS=0
miss() { MISS=1; echo "없음: $1"; }

# gh
if ! command -v gh >/dev/null 2>&1 && [ ! -x "/c/Program Files/GitHub CLI/gh.exe" ]; then
  miss "gh(GitHub CLI) — 설치 후 사람이 gh auth login"
elif ! ( . "$HERE/gh-lib.sh" && gh_auth_check ) >/dev/null 2>&1; then
  miss "GitHub 로그인 — 사람이 직접: gh auth login"
fi

# git 사용자
for k in user.name user.email; do
  [ -n "$(git -C "$MAIN" config --get "$k")" ] || miss "git $k — 사람이 직접: git config --global $k \"<값>\""
done

# push 막기 훅 (#645) — 원래 레포 폴더에 설치돼 있어야 사람이 터미널에서 하는 push 실수도 막힌다
( . "$HERE/gh-lib.sh" >/dev/null 2>&1; gh_prepush_installed "$MAIN" ) || miss "push 막기(pre-push) 훅 — 설치: bash scripts/install-hooks.sh"

# 작업 폴더 자리 — 아직 없는 것은 정상(start.sh 가 만듦) · 정할 수 없거나 잘못 가리키는 것만
if BASE="$(. "$HERE/gh-lib.sh" >/dev/null 2>&1; gh_wt_base "$MAIN" 2>&1)"; then
  if IFS=$'\t' read -r d other mine < <(. "$HERE/gh-lib.sh" >/dev/null 2>&1; gh_wt_foreign "$BASE" "$MAIN"); then
    miss "작업 폴더 자리 — $BASE 에 다른 레포의 작업 폴더가 있음($d). git config ax.worktreeDir <이 레포용 자리>"
  elif [ ! -d "$(dirname "$BASE")" ]; then
    miss "작업 폴더 자리 — $BASE 의 상위 폴더가 없음. git config ax.worktreeDir <자리>"
  fi
else
  miss "작업 폴더 자리 — ${BASE#ERROR: }"
fi

# 도구 설정 점검 (#680) — 명령 직전 훅 연결 · 금지 설정. 설정 파일 자리는 PC 의 <작업 폴더 자리>/local.env 키(경로)로 받는다.
# 파일 안의 글자만 본다(도구 문법은 모름) · 키 · 파일이 없으면 「참고」(빠진 것으로 세지 않음) · 알리기만 한다.
cfg_file() {   # cfg_file <KEY> — local.env 의 값(경로)을 출력. 없으면 실패
  local le="${WTB:-}/local.env" line v
  [ -n "${WTB:-}" ] && [ -f "$le" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in "$1="*) v="${line#*=}"; v="${v#"${v%%[![:space:]]*}"}"; v="${v%"${v##*[![:space:]]}"}"; v="${v#\"}"; v="${v%\"}"; v="${v#\'}"; v="${v%\'}"; [ -n "$v" ] && { printf '%s\n' "${v//\\//}"; return 0; } ;; esac
  done < "$le"
  return 1
}
cfg_has() { grep -Ei -- "$2" "$1" 2>/dev/null | grep -Eqi -- "$3"; }   # cfg_has <파일> <줄 패턴> <같은 줄의 둘째 패턴>
WTB=""; [ -n "${BASE:-}" ] && [ "${BASE#ERROR}" = "$BASE" ] && WTB="$BASE"
if f="$(cfg_file HOOK_CONFIG_FILE)" && [ -f "$f" ]; then
  grep -qi 'guide-inject' "$f" 2>/dev/null || miss "명령 직전 훅 연결 — 도구 설정($f)에 guide-inject 를 부르는 연결이 없음. 연결은 사람이 도구 설정에 (README 「명령 직전 지침 절 보이기」)"
else
  echo "참고: 명령 직전 훅 연결 확인 못 함 — local.env 의 HOOK_CONFIG_FILE 키(도구 설정 파일 경로)가 없거나 파일이 없음(선택)"
fi
if f="$(cfg_file DENY_CONFIG_FILE)" && [ -f "$f" ]; then
  cfg_has "$f" 'push' '(^|[^a-z0-9_/.-])(prod|qa|dev)([^a-z0-9_-]|$)' || miss "금지 설정 A5 — 보호 브랜치(prod · qa · dev)로 push 막기가 도구 설정($f)에 없음 (README 「금지 목록」)"
  cfg_has "$f" 'push' 'force|(^|[[:space:]"'"'"'(])-f([^a-z0-9]|$)' || miss "금지 설정 A6 — force push 막기가 도구 설정($f)에 없음 (README 「금지 목록」)"
  cfg_has "$f" 'tag|:refs/tags' 'tag +(-d|-f|--delete|--force)|--delete|:refs/tags' || miss "금지 설정 A7 — 태그 삭제 · 이동 막기가 도구 설정($f)에 없음 (README 「금지 목록」)"
else
  echo "참고: 금지 설정 확인 못 함 — local.env 의 DENY_CONFIG_FILE 키(도구 설정 파일 경로)가 없거나 파일이 없음(선택)"
fi

# JDK 21 · Node 22 — tools/ 먼저(use-tools.sh) · 없으면 PC 설치. PATH 변경은 이 하위 셸에서만
major() { "$@" 2>&1 | sed -nE 's/^(.*version ")?v?([0-9]+)\..*/\2/p' | head -1; }
while IFS=' ' read -r name want have; do
  [ "$have" = "$want" ] || miss "$name $want$([ "$have" = - ] || echo " (지금: $have)") — 설치하거나 tools.zip 을 $MAIN/tools/ 에 풂"
done < <(
  . "$HERE/use-tools.sh" "$MAIN" >/dev/null 2>&1
  j=java; [ -z "${JAVA_HOME:-}" ] || j="$JAVA_HOME/bin/java"   # gradlew 와 같은 순서
  v="$(command -v "$j" >/dev/null 2>&1 && major "$j" -version)"; echo "JDK 21 ${v:--}"
  v="$(command -v node >/dev/null 2>&1 && major node --version)"; echo "Node 22 ${v:--}"
)

# 빌드 캐시 — build.sh 는 받아 둔 라이브러리만 쓴다
[ -d "${GRADLE_USER_HOME:-$HOME/.gradle}/caches/modules-2" ] || miss "Gradle 캐시 — 처음 한 번: OFFLINE=0 bash scripts/build.sh prod --be"
NPMC="$(. "$HERE/use-tools.sh" "$MAIN" >/dev/null 2>&1; command -v npm >/dev/null 2>&1 && npm config get cache 2>/dev/null)"
[ -z "$NPMC" ] || [ -d "$NPMC/_cacache" ] || miss "npm 캐시 — 처음 한 번: OFFLINE=0 bash scripts/build.sh prod --fe"

# WSL — 선택(스크립트 시험을 빠르게)이라 빠진 것으로 세지 않음
if [ "${NO_WSL:-0}" != 1 ] && . "$HERE/wsl-run.sh" && _wsl_platform && [ -z "$(_wsl_distro 2>/dev/null)" ]; then
  echo "참고: WSL 없음(선택 · 없어도 됨) — 자세히: bash scripts/wsl-run.sh check"
fi

[ "$MISS" = 0 ] && echo "빠진 것 없음"
exit "$MISS"
