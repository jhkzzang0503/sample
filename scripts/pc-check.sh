#!/usr/bin/env bash
# 새 PC 점검 (#471) — 작업 전에 빠진 것만 출력한다. 설치 · 로그인 · 설정은 사람이 한다(아무것도 설치하지 않음).
#
#   bash scripts/pc-check.sh
#   보는 것: gh(설치 · 로그인) · git 사용자 · push 막기 훅(원래 레포 폴더) · 도구 설정의 명령 직전 훅 연결 · 금지 설정(#680) · 작업 폴더 자리 · JDK 21 · Node 22 (tools/ 또는 PC 설치) · shellcheck · OSV-Scanner 없음 알림(참고) · WSL(선택 · 「참고」) · 빌드 캐시(Gradle · npm)
#   도구 설정 파일 자리는 레포에 박지 않는다 — <작업 폴더 자리>/local.env 의 HOOK_CONFIG_FILE · DENY_CONFIG_FILE(경로) 로 받고, 키 · 파일이 없으면 「참고: 확인 못 함」(빠진 것으로 세지 않음).
#   빠진 것이 없으면 「빠진 것 없음」 한 줄. WSL 점검 저장 파일이 없으면 wsl-run.sh 가 한 번 점검해 저장한다.
#   권한 묶음(#728) — 묶음마다 「정한 것(씀 · 안 씀 · 미정) · 사실(있음 · 없음 · 확인 못 함) · 켜는 법」 한 장. 정한 것은 local.env 의 USE_RELEASE · USE_BOARD · USE_WIKI · USE_TOOLS(0 안 씀 · 1 씀 · 없음 미정) — 사실은 적지 않고 볼 때마다 읽는다.
#   정한 것의 판정 순서(#815): local.env 의 USE_* > init.list 의 use 줄(board · wiki) > 미정. 미정이 있으면 출력 맨 끝에 「정할 것: RELEASE BOARD …」 한 줄(init.sh pc 가 읽음).
#   bash scripts/pc-check.sh --decide <RELEASE|BOARD|WIKI|TOOLS>   그 묶음의 정한 것(씀 · 안 씀 · 미정) 한 낱말만 출력(init.sh project 가 씀)
#   「안 씀」은 빠진 것으로 세지 않고, 「씀」인데 없으면 빠진 것 · 「미정」인데 없으면 「참고」. 보드는 로그인 상태 출력에서 범위 이름 project 만 본다(토큰 줄은 출력하지 않음).
# 종료 코드: 0 빠진 것 없음(「참고」만 있어도) · 1 빠진 것 있음 · 2 실행 오류
# 종류: PC 차리기
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요" >&2; exit 2
fi
DECIDE=""
case "${1:-}" in
  "") ;;
  -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  --decide) case "${2:-}" in RELEASE|BOARD|WIKI|TOOLS) DECIDE="$2" ;; *) echo "ERROR: --decide <RELEASE|BOARD|WIKI|TOOLS>" >&2; exit 2 ;; esac ;;
  *) echo "ERROR: 알 수 없는 인자: $1 (-h)" >&2; exit 2 ;;
esac
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || { echo "ERROR: git 레포 안에서 실행하세요" >&2; exit 2; }
MAIN="$(cd "$(dirname "$COMMON")" && pwd)"
MISS=0
miss() { MISS=1; echo "없음: $1"; }

# 작업 폴더 자리 · local.env · 권한 묶음의 정한 것 — 점검보다 먼저 정한다(--decide · 끝의 「정할 것」도 씀)
BASE_ERR=0; BASE="$(. "$HERE/gh-lib.sh" >/dev/null 2>&1; gh_wt_base "$MAIN" 2>&1)" || BASE_ERR=1
WTB=""; [ "$BASE_ERR" = 0 ] && [ -n "$BASE" ] && WTB="$BASE"
cfg_file() {   # cfg_file <KEY> — local.env 의 값(경로)을 출력. 없으면 실패
  local le="${WTB:-}/local.env" line v
  [ -n "${WTB:-}" ] && [ -f "$le" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in "$1="*) v="${line#*=}"; v="${v#"${v%%[![:space:]]*}"}"; v="${v%"${v##*[![:space:]]}"}"; v="${v#\"}"; v="${v%\"}"; v="${v#\'}"; v="${v%\'}"; [ -n "$v" ] && { printf '%s\n' "${v//\\//}"; return 0; } ;; esac
  done < "$le"
  return 1
}
cfg_has() { grep -Eqi -- "$3" <<< "$(grep -Ei -- "$2" "$1" 2>/dev/null)"; }   # cfg_has <파일> <줄 패턴> <같은 줄의 둘째 패턴>
# 권한 묶음의 정한 것(#728 · #815) — 판정 순서: local.env 의 USE_<묶음> > init.list 의 use 줄(board · wiki 만) > 미정. 0 안 씀 · 1 씀 · 그 밖 · 없음 미정 (사람 결정만 · 사실은 적지 않음)
list_use() {   # list_use <묶음> — init.list 의 「use :: board|wiki :: 0|1」 값. 없으면 빈 글
  case "$1" in BOARD|WIKI) ;; *) return 0 ;; esac
  [ -f "$HERE/init.list" ] || return 0
  awk -F' :: ' -v n="$(printf '%s' "$1" | tr 'A-Z' 'a-z')" '{ sub(/\r$/, "") } $1 == "use" { k = $2; v = $3; gsub(/^[ \t]+|[ \t]+$/, "", k); gsub(/^[ \t]+|[ \t]+$/, "", v); if (k == n) { print v; exit } }' "$HERE/init.list"
}
decide() {
  local v; v="$(cfg_file "USE_$1" 2>/dev/null)"
  [ -n "$v" ] || v="$(list_use "$1")"
  case "$v" in 0) echo "안 씀" ;; 1) echo "씀" ;; *) echo "미정" ;; esac
}
if [ -n "${DECIDE:-}" ]; then decide "$DECIDE"; exit 0; fi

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
if [ "$BASE_ERR" = 0 ]; then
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
D_TOOLS="$(decide TOOLS)"; T_MISS=0; T_UNK=0
tmiss() { [ "$D_TOOLS" = "안 씀" ] && return 0; T_MISS=1; miss "$1"; }
tnote() { [ "$D_TOOLS" = "안 씀" ] && return 0; T_UNK=1; echo "$1"; }
if f="$(cfg_file HOOK_CONFIG_FILE)" && [ -f "$f" ]; then
  grep -qi 'guide-inject' "$f" 2>/dev/null || tmiss "명령 직전 훅 연결 — 도구 설정($f)에 guide-inject 를 부르는 연결이 없음. 연결은 사람이 도구 설정에 (README 「명령 직전 지침 절 보이기」)"
else
  tnote "참고: 명령 직전 훅 연결 확인 못 함 — local.env 의 HOOK_CONFIG_FILE 키(도구 설정 파일 경로)가 없거나 파일이 없음(선택)"
fi
if f="$(cfg_file DENY_CONFIG_FILE)" && [ -f "$f" ]; then
  cfg_has "$f" 'push' '(^|[^a-z0-9_/.-])(prod|qa|dev)([^a-z0-9_-]|$)' || tmiss "금지 설정 A5 — 보호 브랜치(prod · qa · dev)로 push 막기가 도구 설정($f)에 없음 (README 「금지 목록」)"
  cfg_has "$f" 'push' 'force|(^|[[:space:]"'"'"'(])-f([^a-z0-9]|$)' || tmiss "금지 설정 A6 — force push 막기가 도구 설정($f)에 없음 (README 「금지 목록」)"
  cfg_has "$f" 'tag|:refs/tags' 'tag +(-d|-f|--delete|--force)|--delete|:refs/tags' || tmiss "금지 설정 A7 — 태그 삭제 · 이동 막기가 도구 설정($f)에 없음 (README 「금지 목록」)"
else
  tnote "참고: 금지 설정 확인 못 함 — local.env 의 DENY_CONFIG_FILE 키(도구 설정 파일 경로)가 없거나 파일이 없음(선택)"
fi

# 권한 묶음 한 장 (#728) — 정한 것 · 사실 · 켜는 법. 알리기만 한다(권한을 주거나 설정을 바꾸지 않음). 조회가 안 되면 「확인 못 함」(빠진 것으로 세지 않음)
GHX=""; if command -v gh >/dev/null 2>&1; then GHX=gh; elif [ -x "/c/Program Files/GitHub CLI/gh.exe" ]; then GHX="/c/Program Files/GitHub CLI/gh.exe"; fi
F_ROLE="확인 못 함"; F_BOARD="확인 못 함"; F_WIKI="확인 못 함"
if [ -n "$GHX" ] && ( . "$HERE/gh-lib.sh" && gh_auth_check ) >/dev/null 2>&1; then
  case "$("$GHX" repo view --json viewerPermission --jq .viewerPermission 2>/dev/null)" in
    ADMIN|MAINTAIN) F_ROLE="maintain" ;; WRITE) F_ROLE="write" ;; TRIAGE|READ) F_ROLE="read" ;;
  esac
  case "$("$GHX" repo view --json hasWikiEnabled --jq .hasWikiEnabled 2>/dev/null)" in true) F_WIKI="있음" ;; false) F_WIKI="없음" ;; esac
  # 로그인 상태 출력에는 가려진 토큰 줄이 섞인다 — 범위 이름 줄만 뽑아 project 가 있는지만 남기고 출력하지 않는다(지침 1장 8)
  SC="$("$GHX" auth status 2>&1 | awk '/Logged in to/{a=0} /Active account: true/{a=1} /Token scopes:/{ if(a){print; f=1} else last=$0 } END{ if(!f && last!="") print last }' | sed -n 's/.*Token scopes: *//p' | head -1 | tr -d "',")"
  if [ -n "$SC" ]; then case " $SC " in *" project "*) F_BOARD="있음" ;; *) F_BOARD="없음" ;; esac; fi
  SC=""
fi
F_BASIC="확인 못 함"; F_REL="확인 못 함"
case "$F_ROLE" in write) F_BASIC="있음"; F_REL="없음" ;; maintain) F_BASIC="있음"; F_REL="있음" ;; read) F_BASIC="없음"; F_REL="없음" ;; esac
F_TOOLS="있음"; [ "$T_UNK" = 1 ] && F_TOOLS="확인 못 함"; [ "$T_MISS" = 1 ] && F_TOOLS="없음"
echo "권한 묶음 (정한 것 · 사실 · 켜는 법) — 자세히: README 「권한 묶음」"
sheet() {   # sheet <묶음> <정한 것> <사실> <켜는 법> <빠진 것 문구>
  local line="  $1 — 정한 것 $2 · 사실 $3"
  [ "$2" != "안 씀" ] && [ "$3" != "있음" ] && line="$line · 켜는 법: $4"
  echo "$line"
  [ "$1" = "도구 연결" ] && return 0    # 도구 연결의 빠진 것은 위의 도구 설정 점검이 이미 센다
  if [ "$3" = "없음" ]; then
    case "$2" in 씀|필수) miss "$5" ;; 미정) echo "참고: $5(정하지 않은 묶음이라 빠진 것으로 세지 않음)" ;; esac
  fi
}
sheet "기본" "필수" "$F_BASIC" "계정에 레포 쓰기(write) 역할 — 레포 관리자에게 요청" "기본 묶음 권한(write) — 워크플로를 쓸 수 없음"
sheet "릴리스" "$(decide RELEASE)" "$F_REL" "계정에 maintain 역할 — 레포 관리자에게 요청 · 안 쓰면 local.env 에 USE_RELEASE=0" "릴리스 묶음 권한(maintain) — qa · prod 는 릴리스 담당 승인 대기로 보고됨"
sheet "보드" "$(decide BOARD)" "$F_BOARD" "사람이 로그인 범위에 project 를 더함(README 「권한 묶음」) · 안 쓰면 USE_BOARD=0" "보드 묶음 권한(project 범위) — 보드 Status · 시작일 · 종료일 칸은 건너뜀"
sheet "위키" "$(decide WIKI)" "$F_WIKI" "레포 설정에서 위키를 켬 · 안 쓰면 USE_WIKI=0" "위키 묶음 — 위키가 꺼져 있음, 사람이 문안을 붙임"
sheet "도구 연결" "$D_TOOLS" "$F_TOOLS" "README 「새 PC 점검」 · 안 쓰면 USE_TOOLS=0" ""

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

# 무설치 도구(shellcheck · OSV-Scanner) — 없으면 알리기만 한다(「참고」 · 빠진 것으로 세지 않음). 없으면 shellcheck 를 쓰는 시험이 건너뛰어지고 취약점 확인이 못 돈다(#1290). 받는 일은 하지 않는다
if [ "$D_TOOLS" != "안 씀" ] && [ -f "$HERE/tools.list" ]; then
  for tn in shellcheck osv-scanner; do
    command -v "$tn" >/dev/null 2>&1 && continue
    bash "$HERE/tools.sh" check "$tn" >/dev/null 2>&1 || echo "참고: $tn 없음(PATH · tools/ 모두) — bash scripts/tools.sh get $tn · 내부망은 bash scripts/tools.sh -h 의 bundle · unpack"
  done
fi

# 빌드 캐시 — build.sh 는 받아 둔 라이브러리만 쓴다
[ -d "${GRADLE_USER_HOME:-$HOME/.gradle}/caches/modules-2" ] || miss "Gradle 캐시 — 처음 한 번: OFFLINE=0 bash scripts/build.sh prod --be"
NPMC="$(. "$HERE/use-tools.sh" "$MAIN" >/dev/null 2>&1; command -v npm >/dev/null 2>&1 && npm config get cache 2>/dev/null)"
[ -z "$NPMC" ] || [ -d "$NPMC/_cacache" ] || miss "npm 캐시 — 처음 한 번: OFFLINE=0 bash scripts/build.sh prod --fe"

# WSL — 선택(스크립트 시험을 빠르게)이라 빠진 것으로 세지 않음
if [ "${_AX_GITBASH_INNER:-0}" != 1 ] && . "$HERE/wsl-run.sh" && _wsl_platform && [ -z "$(_wsl_distro 2>/dev/null)" ]; then
  echo "참고: WSL 없음(선택 · 없어도 됨) — 자세히: bash scripts/wsl-run.sh check"
fi

[ "$MISS" = 0 ] && echo "빠진 것 없음"
UNDEC=""; for n in RELEASE BOARD WIKI TOOLS; do [ "$(decide "$n")" = "미정" ] && UNDEC="$UNDEC $n"; done
[ -z "$UNDEC" ] || echo "정할 것:$UNDEC"
exit "$MISS"
