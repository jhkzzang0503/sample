#!/usr/bin/env bash
# WSL 실행기 (#448) — Windows Git Bash 에서 WSL 이 있으면 같은 폴더(/mnt/c/…)를 WSL 의 bash 로 실행한다. 없으면 Git Bash 그대로.
# 원칙: GitHub 로그인이 필요 없고 · 파일을 바꾸지 않고 · git 을 많이 실행하는 일만 (지금은 스크립트 시험 — test-scripts.sh).
# WSL 은 「있으면 쓰는 가속기」 — 없거나 쓰지 않기로 하면(test-scripts.sh --gitbash) 지금과 같다.
#
#   source 용:  . scripts/wsl-run.sh && wsl_dispatch <폴더> <스크립트> [인자…]
#     WSL 로 실행됐으면 그 종료 코드로 끝냄(exit) · Git Bash 로 할 때는 돌아옴(0) — 부른 쪽이 이어서 실행
#   준비 점검:  bash scripts/wsl-run.sh check     WSL 에 빠진 것을 출력하고 점검 결과를 다시 저장 (설치는 하지 않음)
#
# 「실행: WSL (<배포>)」 · 「실행: Git Bash」 한 줄은 stderr — 결과 형식은 그대로.
# 환경 실패(wsl.exe 오류 · 배포 꺼짐 등 — 안쪽 bash 가 시작되지 않음)만 Git Bash 로 다시 돌리고 알린다. 시험 실패는 다시 돌리지 않는다.
# 점검 결과는 저장한다(매번 묻지 않음): ${WSL_PROBE_FILE:-~/.cache/ax-tools/wsl-probe} — 「ok <배포>」 또는 「none」. none 은 check 로 다시 점검.
#
# 변수:  NO_WSL 은 받지 않는다(붙여도 무시하고 알림 · #1364) — Git Bash 로는 test-scripts.sh --gitbash · _AX_GITBASH_INNER=1 은 그 옵션과 시험이 안에서 정하는 표시 · WSL_DISTRO=<배포>  배포를 지정(기본: bash · git · wslpath 가 있는 첫 배포 — 기본 배포부터)
#        WSL_EXE  wsl.exe 대신 쓸 명령(시험용 가짜) · WSL_PROBE_FILE  저장 파일(시험용)
# 안쪽으로 넘기는 환경 변수: 접두어 TOOL_TESTS_ · CHECK_ (시험 스크립트가 바깥에서 받는 것 — 나머지는 시험이 안에서 정함)
# 안쪽에서만 ALLOW_WSL=1 을 넣는다(스크립트들의 「WSL 에서 실행됨」 멈춤 통과) — 사람이 직접 설정하지 않는다.
#   그 밖에 AX_RUNNER=wsl(다시 넘기지 않음 · Git Bash 로 정하면 바깥에 AX_RUNNER=gitbash) · GIT_OPTIONAL_LOCKS=0 · safe.directory=*(/mnt/c 레포 소유자 확인 · 이 실행에만) · PATH 에서 Windows 경로(/mnt/…) 뺌

WSL_RUN_FWD_RE='^(TOOL_TESTS_|CHECK_)[A-Za-z0-9_]*='
# Windows 전용 묶음 — 항상 Git Bash 로 (#448 원래 세션 결정 2026-12-16)
#   release: build.sh 가 Windows 쪽 tools/(JDK · Node)로 산출물을 만드는 것을 시험 — WSL 의 리눅스 npm 으로 돌리면 시험 대상이 달라짐
#            — 빌드가 도는 사례(--dry-run 없이 release.sh 를 부르는 곳)만 release 묶음에 있고, dry-run 만 쓰는 사례는 releasedry 묶음(WSL)이다 (#1016)
WSL_RUN_WINDOWS_ONLY="release"
wsl_windows_only() { case " $WSL_RUN_WINDOWS_ONLY " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

_wsl_exe() { printf '%s' "${WSL_EXE:-wsl.exe}"; }
_wsl_probe_file() { printf '%s' "${WSL_PROBE_FILE:-$HOME/.cache/ax-tools/wsl-probe}"; }
# Windows 실행 파일에 인자를 넘길 때 MSYS 의 경로 바꾸기를 끈다
_wsl() { MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' "$(_wsl_exe)" "$@"; }
_wsl_winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else printf '%s' "$1"; fi; }

# 실행할 수 있는 곳인가 — Git Bash(MINGW · MSYS) 또는 시험용 WSL_EXE 지정
_wsl_platform() {
  [ -n "${WSL_EXE:-}" ] && return 0
  case "$(uname -s)" in MINGW*|MSYS*) command -v wsl.exe >/dev/null 2>&1 ;; *) return 1 ;; esac
}

# 배포 목록(기본 배포가 먼저) — wsl.exe -l -q 는 UTF-16 으로 출력
_wsl_distros() { _wsl -l -q 2>/dev/null | tr -d '\0\r' | sed '/^[[:space:]]*$/d'; }

# 한 배포 점검 — 빠진 것을 한 줄씩 출력 · 모두 있으면 0
_wsl_check_distro() {
  local out
  out="$(_wsl -d "$1" -e sh -c 'for c in bash git wslpath; do command -v "$c" >/dev/null 2>&1 || echo "$c"; done; echo @@ok' 2>&1 | tr -d '\0\r')"
  case "$out" in *@@ok*) ;; *) echo "실행 안 됨: $(printf '%s' "$out" | head -1)"; return 1 ;; esac
  out="$(printf '%s\n' "$out" | grep -v '^@@ok$')"
  [ -z "$out" ] || { printf '%s\n' "$out" | sed 's/^/없음: /'; return 1; }
}

# 점검하고 저장 — 출력: 쓸 배포 이름(없으면 빈 줄) · verbose=1 이면 빠진 것을 사람용으로
_wsl_probe() {
  local verbose="${1:-0}" f d use="" list miss
  f="$(_wsl_probe_file)"
  if [ -n "${WSL_DISTRO:-}" ]; then list="$WSL_DISTRO"; else list="$(_wsl_distros)"; fi
  if [ -z "$list" ]; then
    [ "$verbose" = 0 ] || echo >&2 "WSL 배포 없음 — 설치(선택): wsl --install -d Ubuntu  (PowerShell · 관리자 · 재부팅 필요할 수 있음)"
  fi
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    if miss="$(_wsl_check_distro "$d")"; then use="$d"; [ "$verbose" = 0 ] || echo "배포 $d: 준비됨" >&2; break; fi
    [ "$verbose" = 0 ] || { echo "배포 $d: 쓸 수 없음"; printf '%s\n' "$miss" | sed 's/^/  /'; } >&2
  done <<< "$list"
  if [ "$verbose" != 0 ] && [ -z "$use" ] && [ -n "$list" ]; then
    echo "  필요한 것: bash · git · wslpath — 예(Ubuntu): sudo apt install git  (gh 는 필요 없음)" >&2
  fi
  mkdir -p "$(dirname "$f")" 2>/dev/null && { if [ -n "$use" ]; then echo "ok $use"; else echo none; fi > "$f.$$" && mv -f "$f.$$" "$f"; } 2>/dev/null
  printf '%s\n' "$use"
}

# 쓸 배포 — 저장된 값 · 없으면 점검. none 이면 빈 값
_wsl_distro() {
  local f l
  f="$(_wsl_probe_file)"
  l="$(head -1 "$f" 2>/dev/null)"
  case "$l" in
    "ok "*) [ -z "${WSL_DISTRO:-}" ] || [ "${l#ok }" = "$WSL_DISTRO" ] && { printf '%s\n' "${l#ok }"; return; } ;;
    none) [ -n "${WSL_DISTRO:-}" ] || return 0 ;;
  esac
  _wsl_probe 0
}

# 안쪽 — $1 표시 파일 · $2 폴더(Windows 경로) · NAME=VALUE… · -- · 스크립트 인자…
# shellcheck disable=SC2016
WSL_RUN_INNER='u() { case "$1" in [A-Za-z]:*) wslpath -u "$1" ;; *) printf "%s\n" "$1" ;; esac; }
m="$(u "$1")" && : > "$m" || exit 97
d="$(u "$2")"; shift 2
while [ $# -gt 0 ] && [ "$1" != -- ]; do export "$1"; shift; done; shift
PATH="$(printf "%s" "$PATH" | tr ":" "\n" | grep -v "^/mnt/" | paste -sd: -)"
n="${GIT_CONFIG_COUNT:-0}"; export "GIT_CONFIG_KEY_$n=safe.directory" "GIT_CONFIG_VALUE_$n=*" GIT_CONFIG_COUNT=$((n+1))
export PATH AX_RUNNER=wsl ALLOW_WSL=1 GIT_OPTIONAL_LOCKS=0
cd "$d" || exit 2
exec bash "$@"'

# wsl_force_gitbash — test-scripts.sh --gitbash (#1011): WSL 을 쓸 수 있는 PC 면 이 실행만 Git Bash 로 정하고(안쪽 표시를 내보냄 · 0) · WSL 이 없으면 건너뜀을 알리고 1
wsl_force_gitbash() {
  if ! _wsl_platform || [ -z "$(_wsl_distro 2>/dev/null)" ]; then
    echo "건너뜀: 쓸 수 있는 WSL 이 없음 — 평소 시험이 이미 Git Bash 로 돈다 (점검: bash scripts/wsl-run.sh check)" >&2; return 1
  fi
  export _AX_GITBASH_INNER=1
}

# wsl_dispatch <폴더> <스크립트> [인자…]
wsl_dispatch() {
  local dir="$1" d mk rc v
  local -a fwd=()
  [ -z "${AX_RUNNER:-}" ] || return 0                            # 이미 정해짐(실행기 안 · 위에서 Git Bash 로 정함)
  _wsl_platform || return 0                                       # Git Bash 가 아님 — 아무것도 출력하지 않음
  export AX_RUNNER=gitbash                                        # 아래 하위 실행(전체 묶음 동시 실행 등)은 다시 정하지 않음
  if [ "${_AX_GITBASH_INNER:-0}" = 1 ]; then echo "실행: Git Bash (--gitbash)" >&2; return 0; fi
  d="$(_wsl_distro)"
  if [ -z "$d" ]; then echo "실행: Git Bash (WSL 없음 · 점검: bash scripts/wsl-run.sh check)" >&2; return 0; fi
  [ -z "${NO_WSL:-}" ] || echo "NO_WSL 은 무시합니다 — Git Bash 로 돌려야 하면 test-scripts.sh --gitbash" >&2
  while IFS= read -r v; do fwd+=("$v"); done < <(env | grep -E "$WSL_RUN_FWD_RE")
  mk="$(mktemp)" && rm -f "$mk" || return 0
  echo "실행: WSL ($d)" >&2
  shift
  _wsl -d "$d" -e bash -c "$WSL_RUN_INNER" bash "$(_wsl_winpath "$mk")" "$(_wsl_winpath "$dir")" "${fwd[@]}" -- "$@"
  rc=$?
  if [ -e "$mk" ]; then rm -f "$mk"; exit "$rc"; fi
  # 안쪽 bash 가 시작되지 않음 = 환경 실패 → 저장값을 지우고 Git Bash 로
  rm -f "$(_wsl_probe_file)" 2>/dev/null
  echo "WSL 실행 실패(환경 · 종료 코드 $rc) — Git Bash 로 다시 실행합니다 (다음 실행 때 다시 점검)" >&2
  echo "실행: Git Bash" >&2
  return 0
}

# 직접 실행: check
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    check)
      if ! _wsl_platform; then echo "Windows Git Bash 가 아님 — WSL 실행기는 쓰지 않음 ($(uname -s))"; exit 0; fi
      [ -z "${NO_WSL:-}" ] || echo "참고: NO_WSL 은 무시됩니다 — Git Bash 로는 test-scripts.sh --gitbash"
      d="$(_wsl_probe 1)"
      if [ -n "$d" ]; then echo "결과: WSL 사용 ($d) — 저장: $(_wsl_probe_file)"; else echo "결과: WSL 사용 안 함(Git Bash) — 저장: $(_wsl_probe_file)"; fi ;;
    -h|--help|"") sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//' ;;
    *) echo "ERROR: 알 수 없는 명령: $1 (check)" >&2; exit 2 ;;
  esac
fi
