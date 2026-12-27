#!/usr/bin/env bash
# WSL 실행기 (#448) — Windows Git Bash 에서 WSL 이 있으면 같은 폴더(/mnt/c/…)를 WSL 의 bash 로 실행한다. 없으면 Git Bash 그대로.
# 원칙: 파일을 바꾸지 않고 · git 을 많이 실행하는 일만 — 스크립트 시험(test-scripts.sh · GitHub 로그인 필요 없음)과
#   GitHub 에 올라간 것만 보는 읽기 검사(#1404 · 아래 「복사본」 — GitHub 조회는 Windows 의 gh.exe 로 · 로그인 · 토큰을 WSL 로 옮기지 않음).
# WSL 은 「있으면 쓰는 가속기」 — 없거나 쓰지 않기로 하면(test-scripts.sh --gitbash) 지금과 같다.
#
#   source 용:  . scripts/wsl-run.sh && wsl_dispatch <폴더> <스크립트> [인자…]
#     WSL 로 실행됐으면 그 종료 코드로 끝냄(exit) · Git Bash 로 할 때는 돌아옴(0) — 부른 쪽이 이어서 실행
#   준비 점검:  bash scripts/wsl-run.sh check     WSL 에 빠진 것을 출력하고 점검 결과를 다시 저장 (설치는 하지 않음) · 복사본 자리 · 크기 · 「받을 수 없는 레포」 기억을 지움
#   복사본 지우기: bash scripts/wsl-run.sh copy-rm  이 레포의 복사본만 지운다 (사람이 말했을 때만 · 다음 실행 때 다시 만든다)
#
# 복사본 (#1404) — check-mix.sh · check-security.sh · review.sh brief 가 스스로 부른다:  . scripts/wsl-run.sh && wsl_copy_dispatch "$0" [인자…] || :
#   WSL 디스크의 읽기용 복사본(~/.cache/ax-tools/repo-copy/<origin 해시>-<이름> · 체크아웃 없음)을 현재 폴더로 두고 **부른 그 파일**(/mnt/… 경로)을 돌린다.
#   복사본은 처음 한 번 스스로 만들고 돌 때마다 받는다(로그인 없이 https · --prune · 태그). 진짜 레포(/mnt/c 의 .git)에는 WSL 의 git 이 닿지 않는다.
#   준비(WSL · 복사본 받기 · gh.exe · 디스크 여유)가 안 되면 까닭 한 줄(stderr) 뒤 돌아온다(0) — 부른 스크립트가 Git Bash 로 이어서 돈다.
#   스크립트가 시작된 뒤에는 그 종료 코드를 그대로 낸다(다시 돌리지 않음). 끝 표시가 없거나 · wsl.exe 의 종료 코드와 다르거나 · 한도 시간을 넘으면 종료 2(결과를 쓰지 않음).
#   이 실행기는 진짜 레포에 origin 을 받아 주지 않는다 — 진짜 레포의 origin/… 을 읽는 쪽은 스스로 받는다(대상 스크립트는 옮기기 전에 지금처럼 받는다).
#   로그인 없이 받을 수 없는 레포(비공개 등) · github.com 이 아닌 origin 은 한 번 알리고 기억해 다시 시도하지 않는다 — 다시 시도: wsl-run.sh check
#   부르는 쪽이 정하는 것: WSL_COPY_ENV=(이름=값 …) · WSL_COPY_PATHENV=(이름=경로 …  안쪽에서 WSL 경로로) · WSL_COPY_NEED="복사본에 있어야 할 커밋 …"
#     WSL_COPY_TAGS=must  태그를 못 받으면 옮기지 않음(없으면 주의 한 줄) · WSL_COPY_TAG="<기준 태그>=<이 레포에서의 커밋>"  복사본의 그 태그가 같을 때만
#   origin 의 호스트가 정확히 github.com 일 때만 쓴다(주소에 든 계정 · 토큰은 버리고 https://github.com/<owner>/<repo>.git 로 받는다 · 기억 · 폴더 이름에는 해시만).
#   WSL_COPY=0  이 호출은 옮기지 않음(승인 직전 재확인) · WSL_COPY_WAIT  받기를 기다리는 초(기본 20) · WSL_COPY_RUN_WAIT  본 실행 한도 초(기본 600 · 넘으면 종료 2)
#   WSL_PROBE_WAIT  배포 점검을 기다리는 초(기본 20) · 시간 초과는 WSL_SLOW_KEEP(기본 600)초 동안 기억해 그동안 WSL 을 부르지 않는다
#   시험용: WSL_COPY_DIR(복사본 자리) · WSL_COPY_URL(받는 주소) · WSL_COPY_GH(gh 자리) · WSL_COPY_OFF_FILE · WSL_SLOW_FILE · WSL_COPY_MIN_KB · WSL_COPY_FWD(더 넘길 변수 이름)
#
# 「실행: WSL (<배포>)」 · 「실행: Git Bash」 한 줄은 stderr — 결과 형식은 그대로.
# 환경 실패(wsl.exe 오류 · 배포 꺼짐 등 — 안쪽 bash 가 시작되지 않음)만 Git Bash 로 다시 돌리고 알린다. 시험 실패는 다시 돌리지 않는다.
# 점검 결과는 저장한다(매번 묻지 않음): ${WSL_PROBE_FILE:-~/.cache/ax-tools/wsl-probe} — 「ok <배포>」 또는 「none」. none 은 check 로 다시 점검.
#
# 변수:  NO_WSL · 바깥의 AX_RUNNER 는 받지 않는다(test-scripts.sh 가 무시하고 알림 · #1364) — Git Bash 로는 test-scripts.sh --gitbash · _AX_GITBASH_INNER=1 은 그 옵션과 시험이 안에서 정하는 표시 · WSL_DISTRO=<배포>  배포를 지정(기본: bash · git · wslpath 가 있는 첫 배포 — 기본 배포부터)
#        WSL_EXE  wsl.exe 대신 쓸 명령(시험용 가짜) · WSL_PROBE_FILE  저장 파일(시험용)
# 안쪽으로 넘기는 환경 변수: 접두어 TOOL_TESTS_ · CHECK_ (시험 스크립트가 바깥에서 받는 것 — 나머지는 시험이 안에서 정함)
# 안쪽에서만 ALLOW_WSL=1 을 넣는다(스크립트들의 「WSL 에서 실행됨」 멈춤 통과) — 사람이 직접 설정하지 않는다.
#   그 밖에 AX_RUNNER=wsl(다시 넘기지 않음 · Git Bash 로 정하면 바깥에 AX_RUNNER=gitbash) · GIT_OPTIONAL_LOCKS=0 · safe.directory=*(/mnt/c 레포 소유자 확인 · 이 실행에만) · PATH 에서 Windows 경로(/mnt/…) 뺌

# 종류: 안쪽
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
# 기다리는 시간을 정해 wsl.exe 실행 — timeout 이 없으면 그냥 실행 · 넘으면 124
_wsl_t() {
  local t="$1"; shift
  if command -v timeout >/dev/null 2>&1; then MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' timeout "$t" "$(_wsl_exe)" "$@"; else _wsl "$@"; fi
}
# WSL 이 시간 안에 답하지 않은 때를 잠깐 기억 — ${WSL_SLOW_KEEP:-600}초 동안은 WSL 을 부르지 않는다(명령마다 기다리지 않게 · 지우기: wsl-run.sh check)
_wsl_slow_file() { printf '%s' "${WSL_SLOW_FILE:-$(dirname "$(_wsl_probe_file)")/wsl-slow}"; }
_wsl_slow_mark() { local f; f="$(_wsl_slow_file)"; mkdir -p "$(dirname "$f")" 2>/dev/null && date +%s > "$f" 2>/dev/null; return 0; }
_wsl_slow_left() {   # 남은 초를 출력 · 기억이 없거나 지났으면 1
  local f t n; f="$(_wsl_slow_file)"; t="$(head -1 "$f" 2>/dev/null || true)"; [[ "$t" =~ ^[0-9]+$ ]] || return 1
  n=$(( t + ${WSL_SLOW_KEEP:-600} - $(date +%s) )); [ "$n" -gt 0 ] || return 1; printf '%s' "$n"
}
_wsl_winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else printf '%s' "$1"; fi; }

# 실행할 수 있는 곳인가 — Git Bash(MINGW · MSYS) 또는 시험용 WSL_EXE 지정
_wsl_platform() {
  [ -n "${WSL_EXE:-}" ] && return 0
  case "$(uname -s)" in MINGW*|MSYS*) command -v wsl.exe >/dev/null 2>&1 ;; *) return 1 ;; esac
}

# 배포 목록(기본 배포가 먼저) — wsl.exe -l -q 는 UTF-16 으로 출력
#   멈춘 WSL 을 끝없이 기다리지 않는다(#1404) — ${WSL_PROBE_WAIT:-20}초 · 넘으면 124
_wsl_distros() { _wsl_t "${WSL_PROBE_WAIT:-20}" -l -q 2>/dev/null | tr -d '\0\r' | sed '/^[[:space:]]*$/d'; return "${PIPESTATUS[0]}"; }

# 한 배포 점검 — 빠진 것을 한 줄씩 출력 · 모두 있으면 0
_wsl_check_distro() {
  local out
  out="$( { _wsl_t "${WSL_PROBE_WAIT:-20}" -d "$1" -e sh -c 'for c in bash git wslpath; do command -v "$c" >/dev/null 2>&1 || echo "$c"; done; echo @@ok' 2>&1; echo "@@rc=$?"; } | tr -d '\0\r')"
  case "$out" in *"@@rc=124"*) echo "실행 안 됨: 시간 안에 답하지 않음"; return 124 ;; esac
  out="$(printf '%s\n' "$out" | sed '/^@@rc=/d')"
  case "$out" in *@@ok*) ;; *) echo "실행 안 됨: $(printf '%s' "$out" | head -1)"; return 1 ;; esac
  out="$(printf '%s\n' "$out" | grep -v '^@@ok$')"
  [ -z "$out" ] || { printf '%s\n' "$out" | sed 's/^/없음: /'; return 1; }
}

# 점검하고 저장 — 출력: 쓸 배포 이름(없으면 빈 줄) · verbose=1 이면 빠진 것을 사람용으로
_wsl_probe() {
  local verbose="${1:-0}" f d use="" list miss slow=0 r
  f="$(_wsl_probe_file)"
  if [ -n "${WSL_DISTRO:-}" ]; then list="$WSL_DISTRO"; else list="$(_wsl_distros)" || { [ $? != 124 ] || slow=1; }; fi
  if [ -z "$list" ]; then
    [ "$verbose" = 0 ] || echo >&2 "WSL 배포 없음 — 설치(선택): wsl --install -d Ubuntu  (PowerShell · 관리자 · 재부팅 필요할 수 있음)"
  fi
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    r=0; miss="$(_wsl_check_distro "$d")" || r=$?
    if [ "$r" = 0 ]; then use="$d"; [ "$verbose" = 0 ] || echo "배포 $d: 준비됨" >&2; break; fi
    [ "$r" != 124 ] || slow=1
    [ "$verbose" = 0 ] || { echo "배포 $d: 쓸 수 없음"; printf '%s\n' "$miss" | sed 's/^/  /'; } >&2
  done <<< "$list"
  if [ "$verbose" != 0 ] && [ -z "$use" ] && [ -n "$list" ]; then
    echo "  필요한 것: bash · git · wslpath — 예(Ubuntu): sudo apt install git  (gh 는 필요 없음)" >&2
  fi
  # 시간 안에 답하지 않아 못 고른 것은 「없음」으로 저장하지 않는다(다음에 다시 점검) — 잠깐 기억만 해 명령마다 기다리지 않게 (#1404)
  if [ -z "$use" ] && [ "$slow" = 1 ]; then _wsl_slow_mark; printf '\n'; return 0; fi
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
export PATH AX_RUNNER=wsl _AX_FROM_RUNNER=1 ALLOW_WSL=1 GIT_OPTIONAL_LOCKS=0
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

# ---------------------------------------------------------------- 복사본에서 돌리기 (#1404)
WSL_COPY_ENV=() WSL_COPY_PATHENV=() WSL_COPY_NEED=""
_wsl_copy_off_file() { printf '%s' "${WSL_COPY_OFF_FILE:-$(dirname "$(_wsl_probe_file)")/wsl-copy-off}"; }
_wsl_copy_gb() { echo "실행: Git Bash ($1)" >&2; return 0; }
# origin 주소 → 「열쇠 · 받는 주소 · GH_REPO · 이름」(구분자 \037 — 빈 칸이 있어도 밀리지 않게 탭이 아님)
#   호스트가 정확히 github.com 일 때만 받는 주소를 준다(https://github.com/<owner>/<repo>.git 로 고쳐 씀 — 주소에 든 계정 · 토큰은 버린다). 아니면 빈 칸 → Git Bash.
#   열쇠 · 이름에는 주소 글자를 쓰지 않는다: github 은 「github.com/owner/repo」, 그 밖은 해시(기억 파일 · 폴더 이름 · 알림 줄에 계정이 남지 않게).
_wsl_copy_origin() {
  local u="$1" key url="" repo="" nm=repo
  u="${u%/}"; u="${u%.git}"
  if [[ "$u" =~ ^((https?|ssh|git)://)?([^/@]+@)?[Gg][Ii][Tt][Hh][Uu][Bb]\.[Cc][Oo][Mm](:[0-9]+)?[:/]([^/:@]+)/([^/:@]+)$ ]]; then
    repo="${BASH_REMATCH[5]}/${BASH_REMATCH[6]}"; url="https://github.com/$repo.git"
    key="github.com/$(printf '%s' "$repo" | tr 'A-Z' 'a-z')"; nm="$(printf '%s' "${BASH_REMATCH[6]}" | tr -c 'A-Za-z0-9._-' '_')"
  else
    key="other/$(printf '%s' "$u" | sha1sum 2>/dev/null | cut -c1-16)"
  fi
  [ -z "${WSL_COPY_URL:-}" ] || url="$WSL_COPY_URL"
  printf '%s\037%s\037%s\037%s-%s\n' "$key" "$url" "$repo" "$(printf '%s' "$key" | sha1sum 2>/dev/null | cut -c1-12)" "$nm"
}
# 준비(안쪽) — <fetch|make> <복사본 자리(빈 값 = 기본)> <이름> <주소> <기다릴 초> <여유 KB> <태그: must|warn> <기준 태그=커밋 또는 빈 값> [있어야 할 커밋…]
#   wsl.exe 는 부른 폴더(진짜 레포 · 이슈 작업 폴더)에서 시작한다 — 먼저 / 로 옮겨 git 이 그 레포를 찾지 않게 한다.
#   종료: 0 됨(stdout 에 복사본 경로) · 80 복사본 없음 · 87 모의 커밋(git commit-tree)을 만들지 못함 · 88 awk 가 검사 정규식({n,})을 모름 · 89 태그를 받지 못함 · 맞지 않음 · 90 못 만듦 · 91 받지 못함
#         93 로그인 없이 받을 수 없음 · 94 디스크 여유 모자람 · 95 다른 origin · 96 필요한 커밋 없음 · 98 받기가 시간 안에 안 끝남
#   만들다 끊긴 <이름>.new-<숫자> 는 잠금을 잡았을 때만 · 하루 넘은 것만 지운다(이 스크립트가 만든 이름뿐).
# shellcheck disable=SC2016
WSL_COPY_PREP='mode="$1" base="$2" name="$3" url="$4" wait="$5" min="$6" tags="$7" tagref="$8"; shift 8
[ -n "$base" ] || base="$HOME/.cache/ax-tools/repo-copy"
case "$base" in [A-Za-z]:*) base="$(wslpath -u "$base")" ;; esac
c="$base/$name"
cd / || exit 90
export GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0
printf "ghp_%s\n" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa | awk "/gh[pousr]_[a-z0-9]{36,}/ { f = 1 } END { exit !f }" 2>/dev/null || exit 88
tmo() { if command -v timeout >/dev/null 2>&1; then timeout "$@"; else shift; "$@"; fi; }
run() { if command -v flock >/dev/null 2>&1; then tmo "$wait" flock "$c.lock" "$@"; else tmo "$wait" "$@"; fi; }
noauth() { case "$1" in *"could not read Username"*|*"Authentication failed"*|*"epository not found"*|*"terminal prompts disabled"*|*"returned error: 40"*) return 0 ;; esac; return 1; }
room() { a="$(df -Pk "$base" 2>/dev/null | awk "NR==2 { print \$4 }")"; [ -z "$a" ] || [ "$a" -ge "$min" ]; }
if [ "$mode" = make ]; then
  [ -d "$c/.git" ] && exit 0
  mkdir -p "$base" || exit 90
  room || exit 94
  t="$c.new-$$"
  git init -q "$t" && git -C "$t" remote add origin "$url" || { rm -rf "$t"; exit 90; }
  e="$(tmo "$wait" git -C "$t" fetch --quiet origin 2>&1)" || { r=$?; rm -rf "$t"; [ "$r" != 124 ] || exit 98; if noauth "$e"; then exit 93; fi; printf "%s\n" "$e" | head -1 >&2; exit 91; }
  mv -T "$t" "$c" 2>/dev/null || rm -rf "$t"
  [ -d "$c/.git" ] || exit 90
  exit 0
fi
[ -d "$c/.git" ] || exit 80
[ "$(git -C "$c" config --get remote.origin.url)" = "$url" ] || exit 95
room || exit 94
if command -v flock >/dev/null 2>&1; then
  flock -n "$c.lock" find "$base" -maxdepth 1 -type d -name "$name.new-[0-9]*" -mtime +0 -exec rm -rf {} + 2>/dev/null || :
fi
e="$(run git -C "$c" fetch --quiet --prune origin 2>&1)" || { r=$?; [ "$r" != 124 ] || exit 98; if noauth "$e"; then exit 93; fi; printf "%s\n" "$e" | head -1 >&2; exit 91; }
if ! run git -C "$c" fetch --quiet --tags origin >/dev/null 2>&1; then
  [ "$tags" != must ] || exit 89
  printf "주의: 일부 태그를 받지 못했습니다 (WSL 복사본)\n" >&2
fi
if [ -n "$tagref" ]; then [ "$(git -C "$c" rev-parse --verify --quiet "refs/tags/${tagref%%=*}^{commit}" 2>/dev/null)" = "${tagref#*=}" ] || exit 89; fi
for s in "$@"; do git -C "$c" cat-file -e "$s^{commit}" 2>/dev/null || exit 96; done
export GIT_AUTHOR_NAME=copy-check GIT_AUTHOR_EMAIL=copy-check@localhost GIT_COMMITTER_NAME=copy-check GIT_COMMITTER_EMAIL=copy-check@localhost
t="$(git -C "$c" mktree </dev/null 2>/dev/null)" && [ -n "$t" ] && git -C "$c" commit-tree "$t" -m "준비 점검" >/dev/null 2>&1 || exit 87
printf "%s\n" "$c"'
# 실행(안쪽) — <표시 파일> <복사본 경로> <gh 자리> <스크립트> [이름=값 | P:이름=경로]… -- [인자…]
#   표시 파일: 스크립트를 시작하기 직전에 빈 파일 · 끝나면 종료 코드 한 줄. 진짜 레포를 여는 safe.directory 는 넣지 않는다.
# shellcheck disable=SC2016
WSL_COPY_RUN='u() { case "$1" in [A-Za-z]:*) wslpath -u "$1" ;; *) printf "%s\n" "$1" ;; esac; }
m="$(u "$1")" c="$2" g="$(u "$3")" s="$(u "$4")"; shift 4
cd "$c" || exit 90
while [ $# -gt 0 ] && [ "$1" != -- ]; do
  case "$1" in P:*) v="${1#P:}"; export "${v%%=*}=$(u "${v#*=}")" ;; *) export "$1" ;; esac; shift
done; shift
PATH="$(printf "%s" "$PATH" | tr ":" "\n" | grep -v "^/mnt/" | paste -sd: -)"
b="$c/.git/ax-bin"
[ -f "$s" ] && [ -x "$g" ] && mkdir -p "$b" && printf "#!/bin/sh\nexec \"%s\" \"\$@\"\n" "$g" > "$b/gh.$$" && chmod +x "$b/gh.$$" && mv -f "$b/gh.$$" "$b/gh" || exit 92
PATH="$b:$PATH"
"$b/gh" --version >/dev/null 2>&1 || exit 92
export PATH AX_RUNNER=wsl ALLOW_WSL=1 GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 WSLENV="GH_REPO${WSLENV:+:$WSLENV}"
# 모의 머지 커밋(git commit-tree — 순서 충돌 확인)용 작성자 — WSL 에는 git 사용자 정보가 없다. 고정 글자 · 사람 계정을 옮기지 않음 · 이 커밋은 어디에도 올라가지 않는다
export GIT_AUTHOR_NAME=copy-check GIT_AUTHOR_EMAIL=copy-check@localhost GIT_COMMITTER_NAME=copy-check GIT_COMMITTER_EMAIL=copy-check@localhost
: > "$m" || exit 97
bash "$s" "$@"; rc=$?
printf "%s\n" "$rc" > "$m"
exit "$rc"'

# wsl_copy_dispatch <부른 스크립트 파일> [인자…] — 복사본에서 돌았으면 그 종료 코드로 끝냄(exit) · Git Bash 로 할 때는 돌아옴(0)
wsl_copy_dispatch() {
  local script="$1" d o key url repo name gh mk rc c="" why="" wait v f m st left
  local -a env=()
  shift
  [ "${WSL_COPY:-}" != 0 ] || return 0                              # 부른 쪽이 끔(승인 직전 재확인)
  [ -z "${AX_RUNNER:-}" ] || return 0                               # 실행기 안 · 시험
  [ "${GH_LIB_TEST:-0}" != 1 ] || [ -n "${WSL_EXE:-}" ] || return 0   # 시험은 가짜 wsl.exe 를 줄 때만
  _wsl_platform || return 0
  o="$(git remote get-url origin 2>/dev/null)" && [ -n "$o" ] || return 0
  IFS=$'\037' read -r key url repo name < <(_wsl_copy_origin "$o")
  f="$(_wsl_copy_off_file)"
  if [ -f "$f" ] && grep -qxF -- "$name" "$f" 2>/dev/null; then return 0; fi   # 받을 수 없는 레포로 기억됨 — 조용히 Git Bash (기억에는 해시 이름만 적는다)
  if left="$(_wsl_slow_left)"; then _wsl_copy_gb "WSL 이 조금 전 시간 안에 답하지 않음 — ${left}초 뒤 다시 시도 · 바로: bash scripts/wsl-run.sh check"; return 0; fi
  d="$(_wsl_distro 2>/dev/null)" || d=""
  if [ -z "$d" ]; then
    if _wsl_slow_left >/dev/null; then _wsl_copy_gb "WSL 이 시간 안에 답하지 않음"; else _wsl_copy_gb "WSL 없음 · 점검: bash scripts/wsl-run.sh check"; fi
    return 0
  fi
  _wsl_copy_off() { mkdir -p "$(dirname "$f")" 2>/dev/null && printf '%s\n' "$name" >> "$f" 2>/dev/null; _wsl_copy_gb "$1 — 복사본을 쓰지 않음 · 다음부터 알리지 않음 · 다시 시도: bash scripts/wsl-run.sh check"; }
  [ -n "$url" ] || { _wsl_copy_off "origin 이 github.com 이 아님"; return 0; }
  gh="${WSL_COPY_GH:-}"
  if [ -z "$gh" ]; then
    gh="$(command -v gh 2>/dev/null)" || gh=""
    [ -n "$gh" ] || { [ ! -x "/c/Program Files/GitHub CLI/gh.exe" ] || gh="/c/Program Files/GitHub CLI/gh.exe"; }
    case "$gh" in *.exe) ;; "") ;; *) [ ! -f "$gh.exe" ] || gh="$gh.exe" ;; esac
    case "$gh" in *.exe) ;; *) _wsl_copy_gb "gh.exe 를 찾지 못함"; return 0 ;; esac
  fi
  script="$(cd "$(dirname "$script")" 2>/dev/null && pwd)/$(basename "$script")"
  [ -f "$script" ] || return 0
  case "$name" in -*) _wsl_copy_gb "복사본 이름을 만들지 못함"; return 0 ;; esac
  wait="${WSL_COPY_WAIT:-20}"; [[ "$wait" =~ ^[0-9]+$ ]] && [ "$wait" -gt 0 ] || wait=20
  _wsl_copy_prep() { _wsl_t "$(( $2 + 10 ))" -d "$d" -e bash -c "$WSL_COPY_PREP" bash "$1" "${WSL_COPY_DIR:-}" "$name" "$url" "$2" "${WSL_COPY_MIN_KB:-204800}" "${WSL_COPY_TAGS:-warn}" "${WSL_COPY_TAG:-}" $WSL_COPY_NEED | tr -d '\0\r'; return "${PIPESTATUS[0]}"; }
  c="$(_wsl_copy_prep fetch "$wait")"; rc=$?
  if [ "$rc" = 80 ]; then
    echo "복사본을 처음 만듭니다 (한 번 · WSL $d · 몇 분 걸릴 수 있음)" >&2
    _wsl_copy_prep make 180 >/dev/null; rc=$?
    [ "$rc" != 0 ] || { c="$(_wsl_copy_prep fetch "$wait")"; rc=$?; }
  fi
  c="${c##*$'\n'}"
  case "$rc" in
    0) [ -n "$c" ] || why="복사본 경로를 받지 못함" ;;
    93) _wsl_copy_off "로그인 없이 받을 수 없는 레포"; return 0 ;;
    87) why="WSL 에서 모의 커밋(git commit-tree)을 만들지 못함 — 순서 충돌 확인이 빠지지 않게 옮기지 않음" ;;
    88) why="WSL 의 awk 가 검사 정규식({n,})을 모름" ;;
    89) why="복사본이 태그를 받지 못했거나 기준 태그가 이 레포와 다름" ;;
    90) why="복사본을 만들지 못함" ;;
    91) why="GitHub 에서 받지 못함 — 옛 복사본으로 돌지 않음" ;;
    94) why="WSL 디스크 여유가 모자람" ;;
    95) why="복사본의 origin 이 이 레포와 다름" ;;
    96) why="복사본에 필요한 커밋이 없음" ;;
    98|124|137) why="WSL · 받기가 정한 시간(${wait}초) 안에 끝나지 않음"; _wsl_slow_mark ;;
    *) why="WSL 실행 실패(종료 코드 $rc)"; rm -f "$(_wsl_probe_file)" 2>/dev/null ;;
  esac
  [ -z "$why" ] || { _wsl_copy_gb "$why"; return 0; }
  [ -z "$repo" ] || env+=("GH_REPO=$repo")
  # 커밋 줄임 글자 수를 이 레포와 같게 — git 은 레포가 클수록 줄임을 길게 쓰는데 복사본은 작아서 결과 글의 커밋 글자 수가 달라진다
  v="$(git rev-list --abbrev-commit -n 20 --all 2>/dev/null | awk '{ n = length($1); if (m == "" || n < m) m = n } END { print m }')" || v=""
  ! [[ "$v" =~ ^[0-9]+$ ]] || env+=("GIT_CONFIG_COUNT=1" "GIT_CONFIG_KEY_0=core.abbrev" "GIT_CONFIG_VALUE_0=$v")
  while IFS= read -r v; do [ -z "$v" ] || env+=("$v"); done < <(env | grep -E "$WSL_RUN_FWD_RE")
  for v in ${WSL_COPY_FWD:-}; do [ -z "${!v+x}" ] || env+=("$v=${!v}"); done
  for v in "${WSL_COPY_ENV[@]+"${WSL_COPY_ENV[@]}"}"; do [ -z "$v" ] || env+=("$v"); done
  for v in "${WSL_COPY_PATHENV[@]+"${WSL_COPY_PATHENV[@]}"}"; do
    case "$v" in "") ;; *=/dev/null) env+=("$v") ;; *) env+=("P:${v%%=*}=$(_wsl_winpath "${v#*=}")") ;; esac   # /dev/null 은 경로로 바꾸지 않고 그대로
  done
  mk="$(mktemp)" && rm -f "$mk" || return 0
  echo "실행: WSL 복사본 ($d)" >&2
  m="${WSL_COPY_RUN_WAIT:-600}"; [[ "$m" =~ ^[0-9]+$ ]] && [ "$m" -gt 0 ] || m=600
  _wsl_t "$m" -d "$d" -e bash -c "$WSL_COPY_RUN" bash "$(_wsl_winpath "$mk")" "$c" "$(_wsl_winpath "$gh")" "$(_wsl_winpath "$script")" ${env[@]+"${env[@]}"} -- "$@"
  rc=$?
  [ "$rc" != 124 ] || _wsl_slow_mark
  if [ ! -e "$mk" ]; then
    # 스크립트가 시작되지 않음 = 환경 실패 → Git Bash 로
    case "$rc" in 92) why="WSL 에서 gh.exe 를 부르지 못함" ;; 124) why="WSL 이 ${m}초 안에 시작하지 않음" ;; *) why="WSL 실행 실패(환경 · 종료 코드 $rc)"; rm -f "$(_wsl_probe_file)" 2>/dev/null ;; esac
    _wsl_copy_gb "$why"; return 0
  fi
  st="$(head -1 "$mk" 2>/dev/null | tr -d '\r')"; rm -f "$mk"
  # 시작한 뒤에는 다시 돌리지 않는다(이미 나간 출력이 두 번 나가지 않게). 끝 표시와 wsl.exe 의 종료 코드가 같을 때만 그 코드로 끝낸다.
  if [[ "$st" =~ ^[0-9]+$ ]] && [ "$st" = "$rc" ]; then exit "$st"; fi
  if [ "$rc" = 124 ]; then echo "ERROR: WSL 복사본 실행이 ${m}초 안에 끝나지 않았습니다 — 이 결과를 쓰지 않습니다 · 같은 명령을 다시 실행하세요" >&2
  elif [[ "$st" =~ ^[0-9]+$ ]]; then echo "ERROR: WSL 의 종료 코드($rc)가 스크립트의 끝 표시($st)와 다릅니다 — 이 결과를 쓰지 않습니다 · 같은 명령을 다시 실행하세요" >&2
  else echo "ERROR: WSL 이 도는 중에 끊겼습니다(끝 표시 없음 · 종료 코드 $rc) — 이 결과를 쓰지 않습니다 · 같은 명령을 다시 실행하세요" >&2; fi
  exit 2
}

# 복사본 보기 · 지우기 (check · copy-rm 이 씀) — 이 레포(현재 폴더의 origin)의 것만
_wsl_copy_name() {
  local o key url repo name
  o="$(git remote get-url origin 2>/dev/null)" && [ -n "$o" ] || return 1
  IFS=$'\037' read -r key url repo name < <(_wsl_copy_origin "$o")
  printf '%s\t%s\n' "$key" "$name"
}
# shellcheck disable=SC2016
WSL_COPY_INFO='base="$2"; [ -n "$base" ] || base="$HOME/.cache/ax-tools/repo-copy"; case "$base" in [A-Za-z]:*) base="$(wslpath -u "$base")" ;; esac
c="$base/$3"
cd / || exit 1
case "$1" in
  info) if [ -d "$c/.git" ]; then echo "복사본: $c ($(du -sh "$c" 2>/dev/null | cut -f1))"; else echo "복사본: 아직 없음 ($c · 대상 명령을 처음 돌릴 때 만든다)"; fi ;;
  rm) if [ -d "$c" ]; then rm -rf "$c" "$c.lock" && echo "지움: $c"; else echo "지울 복사본 없음: $c"; fi ;;
esac'

# 직접 실행: check
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    check)
      if ! _wsl_platform; then echo "Windows Git Bash 가 아님 — WSL 실행기는 쓰지 않음 ($(uname -s))"; exit 0; fi
      [ -z "${NO_WSL:-}" ] || echo "참고: NO_WSL 은 무시됩니다 — Git Bash 로는 test-scripts.sh --gitbash"
      d="$(_wsl_probe 1)"
      if [ -n "$d" ]; then echo "결과: WSL 사용 ($d) — 저장: $(_wsl_probe_file)"; else echo "결과: WSL 사용 안 함(Git Bash) — 저장: $(_wsl_probe_file)"; fi
      # 복사본 (#1404) — 「받을 수 없는 레포」 기억을 지우고(다음 실행 때 다시 시도) 이 레포의 복사본 자리 · 크기를 보인다
      f="$(_wsl_copy_off_file)"
      if [ -s "$f" ]; then rm -f "$f" && echo "복사본: 「받을 수 없는 레포」 기억을 지움 — 다음 실행 때 다시 시도"; fi
      f="$(_wsl_slow_file)"; if [ -e "$f" ]; then rm -f "$f" && echo "WSL 「시간 안에 답하지 않음」 기억을 지움"; fi
      if [ -n "$d" ] && kn="$(_wsl_copy_name)"; then _wsl -d "$d" -e bash -c "$WSL_COPY_INFO" bash info "${WSL_COPY_DIR:-}" "${kn#*$'\t'}" | tr -d '\0\r'; fi ;;
    copy-rm)
      _wsl_platform || { echo "Windows Git Bash 가 아님 — 복사본 없음"; exit 0; }
      d="$(_wsl_distro)"; [ -n "$d" ] || { echo "쓸 수 있는 WSL 이 없음 — 복사본 없음"; exit 0; }
      kn="$(_wsl_copy_name)" || { echo "ERROR: git 레포(origin 있음) 안에서 실행하세요" >&2; exit 2; }
      _wsl -d "$d" -e bash -c "$WSL_COPY_INFO" bash rm "${WSL_COPY_DIR:-}" "${kn#*$'\t'}" | tr -d '\0\r' ;;
    -h|--help|"") awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0" ;;
    *) echo "ERROR: 알 수 없는 명령: $1 (check · copy-rm)" >&2; exit 2 ;;
  esac
fi
